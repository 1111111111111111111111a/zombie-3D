extends Node3D
## 《废土孤影》3D 原型 · 第一章试验场
## 俯视 3D 镜头，程序化低模角色与场景。加 `-- --demo` 走自动演示（配 --write-movie 录屏）。

const WORLD_SIZE := 128.0   # v0.66 局部地图「营地 + 周边」：尺寸与布置定义见 WorldMap3D
const CAM_OFFSET := Vector3(0.0, 9.8, 8.0)
const CorpseScript := preload("res://scripts/corpse3d.gd")
const WorldRegionsScript := preload("res://scripts/world_regions.gd")
const LocalRegionMapScript := preload("res://scripts/local_region_map.gd")
const BuildSysScript := preload("res://scripts/build_system3d.gd")
const BuildPieceScript := preload("res://scripts/build_piece3d.gd")
const CAM_LOOK_Y := 1.1
# 移动时镜头滞后缓动（v0.14）：镜头目标点往速度反方向拖 CAM_LAG_TIME 秒·移速（跑满速约拖后 0.17m ≈ 镜头距离的 1.4%）
# 觉得影响操作把它改成 false 就完全关闭
const CAM_LAG_ENABLED := true
const CAM_LAG_TIME := 0.03

# v0.66 主公路折线改用 WorldMap3D.ROAD_PTS（沿用原折线并向东西两端延到地图边缘）

const LootCrateScript = preload("res://scripts/loot_crate3d.gd")
const WreckCarScript = preload("res://scripts/car_wreck3d.gd")
const SearchLightScript = preload("res://scripts/searchlight3d.gd")
# v0.62 探照灯瞭望塔：位置 / 摆动中心朝向(180=朝南) / 左右各摆多少度 / 来回周期秒
const SEARCHLIGHT_POS := Vector3(7.6, 0.0, -13.6)
const SEARCHLIGHT_YAW := 180.0
const SEARCHLIGHT_SWEEP := 46.0
const SEARCHLIGHT_PERIOD := 9.6
# v0.61 废弃车布置点：[x, z, 样式(0轿车/1两厢/2皮卡/3厢货/4烧毁), 朝向角度(999=沿路方向), seed, 缩放]
const WRECK_SPOTS := [
	[-10.6, 2.30, 0, 999.0, 101, 1.0],
	[-20.0, 3.35, 4, 999.0, 102, 1.0],
	[-30.6, 5.45, 2, 999.0, 103, 1.0],
	[10.2, -6.6, 3, 999.0, 104, 1.0],
	[16.4, -14.7, 1, 999.0, 105, 1.0],
	[24.6, -22.8, 0, 999.0, 106, 1.0],
	[33.6, -29.0, 2, 999.0, 107, 1.0],
	[42.0, -33.2, 3, 999.0, 108, 1.0],
	[-14.8, 6.9, 1, 130.0, 109, 1.0],
	[19.5, 2.6, 4, 55.0, 110, 1.0],
	[-4.3, -17.4, 2, -40.0, 111, 1.0],
	[3.2, -18.6, 3, 30.0, 112, 1.0],
	[-24.6, -6.6, 1, 110.0, 113, 1.0],
	[11.8, 13.6, 0, -70.0, 114, 1.0],
	[50.9, -34.1, 4, 22.0, 216, 0.95],   # v0.66 加油站棚外烧毁车壳
]

var rng := RandomNumberGenerator.new()
var player: Player3D
var cam: Camera3D
var hud: Hud3D
var demo: DemoBot
var tree_demo: ResourceNode3D
var rock_demo: ResourceNode3D
var kills := 0
var demo_mode := false
var showcase_mode := false
var faceshot_mode := false
var hairshot_mode := false
var _hair_t := 0.0
var _face_t := 0.0
var topmove_mode := false   # v0.14 俯视角移动演示（--topmove）：走正式游戏镜头 + HUD，脚本驱动走/斜切/掉头/跑/停
var _topmove_t := 0.0
var topgather_mode := false # v0.15 俯视角采集演示（--topgather）：正式镜头 + HUD，砍树 → 挖矿（中断保留 50%）→ 重采崩裂
var topidle_mode := false   # v0.15 俯视角待机演示（--topidle）：正式镜头 + HUD，原地站 7.5s 看微动
var _topidle_t := 0.0
var topcrouch_mode := false  # v0.17 俯视角蹲伏演示（--topcrouch）：正式镜头 + HUD，站 → 下蹲 → 蹲姿待机 → 蹲走/蹲着转向 → 起身
var _topcrouch_t := 0.0
var topslash_mode := false    # v0.17 俯视角挥砍演示（--topslash）：正式镜头 + HUD，原地朝左前下方连挥 3 刀，看战斗挥砍的动作与刀光
var _topslash_t := 0.0
var _topslash_swung := 0
var zomlife_mode := false
var _zomlife_t := 0.0
var _zomlife_stage := 0
var _zomlife_zs: Array = []
var _zomlife_atk_seen := {}
var _zomlife_atk_cnt := 0
var _zomlife_rec_max := 0
var _zomlife_fed_frames := 0
var _zomlife_min_pair := 9.99
var _zomlife_rose_cnt := 0
var _zomlife_done := false
var _zomlife_min_flame := 99.0
var _zomlife_tor_swing := 0
var _zomlife_burn_hit := 0
var _zomlife_last_sw_idx := -1.0
var topwalk_mode := false   # 俯视角丧尸行走/追人演示（--topwalk，正式镜头+HUD）
var _topwalk_t := 0.0
var _topwalk_stage := 0
var _tw_z: Zombie3D = null
var zomwalk_mode := false   # 丧尸行走展示（--zomwalk）
var zomdown_mode := false   # v0.30 丧尸倒地躺平 / 趴地起身展示（--zomdown）
var _zdown_t := 0.0
var _zdown_stage := 0
var topdown_mode := false   # v0.31 俯视角正式镜头：丧尸倒下→爬起 / 趴下→爬起（--topdown）
var _topdown_t := 0.0
var gunpose_mode := false
var topgun_mode := false
var mobgun_mode := false   # v0.37 手机触屏 UI：换弹 + 切换武器正式俯视角演示（--mobgun）
var mobgun_close := false  # 近景看弹匣/拉栓细节（--mobgunclose）
var sgdemo_mode := false    # 土制猎枪单发拉栓演示（--sgdemo 正式俯视角 + 手机 HUD）
var sgdemo_close := false   # 左前上方近景看左手拉栓/抛壳细节（--sgclose）
var _sg_t := 0.0
var slashrange_mode := false  # 柴刀去刀光与命中扇形范围验收（--slashrange）
var mlock_mode := false       # 近战锁定最近的怪验收（--mlock，真实玩法按住开火路径）
var build_sys: Node = null
var builddemo_mode := false   # v0.56 建造系统正式俯视角演示（--builddemo）
var buildtest_mode := false   # v0.56 建造系统无头测试（--build）
var floortest_mode := false   # v0.81 多楼层家园建造无头测试（--floor）
var floordemo_mode := false   # v0.81 多楼层家园建造正式俯视角演示（--floordemo）
var _fd_t := 0.0
var _fd_step := 0
var _fd_timer := 0.0
var _fd_done := {}
var _bd_t := 0.0
var _bd_done := {}
var goredemo_mode := false   # v0.57 命中爆浆/断肢/飞头正式俯视角演示（--goredemo）
var goretest_mode := false   # v0.57 命中爆浆/断肢/飞头无头测试（--gore）
var _gd_t := 0.0
var _gd_z := {}
var _gd_fired := {}
var _gd_last_fire_t := -9.0
var atmoshot_mode := false   # v0.58 氛围验收演示（--atmoshot）：正式俯视角 + 手机 HUD
var cratedemo_mode := false  # v0.60 物资箱验收演示（--cratedemo）：去高亮 + 4 种样式，正式俯视角 + 手机 HUD
var cardemo_mode := false    # v0.61 废弃车验收演示（--cardemo）：5 种废弃车一排过镜，俯视角 + 手机 HUD
var _car_t := 0.0
var lightdemo_mode := false  # v0.62 探照灯验收演示（--lightdemo）：正式俯视角 + 手机 HUD
var _light_t := 0.0
var mapsweep_mode := false   # v0.66 局部地图巡览演示（--mapsweep）：正式俯视角 + HUD 逐区走一遍
var _ms_t := 0.0
var _ms_idx := -1
var mapoverview_mode := false  # v0.66 整图俯视截图（--mapoverview）：正交俯拍存 docs/map_v066_overview.png
var _mo_t := 0.0
var _mo_saved := false
var _env: Environment = null
const FogFxScript = preload("res://scripts/fog_fx3d.gd")
var fog_fx: Node3D = null   # v0.88.1 迷雾可见化（屏幕雾层 + 世界雾席）
var _fade_roofs: Array = []   # v0.66 会挡俯视角镜头的屋顶：玩家走到屋顶南侧/底下时自动变透明
var searchlight: Node3D
var _cd_t := 0.0
var _atm_t := 0.0
var _atm_z := {}
var _atm_fired := 0
var _bkey_prev := {}
var survival_mode := false   # 搜刮+回血+背包制作闭环验收（--survival）
var lootclose_mode := false
var toolb_mode := false          # 方案 B 正式俯视角验收：新武器+耐久+UZI+LDoE 采集键+背包重做（--toolb）
var toolclose_mode := false      # 新工具/UZI/火把近景握持检查并自动存 PNG（--toolclose）
var uidemo_mode := false         # v0.67 UI 演示：主/副武器切换 + 采集共享攻击键 + 背包主副武器页（--uidemo）
var geardemo_mode := false        # v0.73 穿戴装备验收演示：背包「穿戴装备」页制作粗麻短裤/背心 + 穿脱 + 穿着采麻（--geardemo）
var geartest_mode := false        # v0.73 穿戴装备无头测试（--gear）
var bagtest_mode := false         # v0.82 明日之后式背包无头测试（--bag）
var bagdemo_mode := false         # v0.82 背包验收演示（--bagdemo）
var bagshot_mode := false         # v0.83 背包静态抽帧核对（--bagshot）
var _bagshot_t := 0.0
var _bagshot_step := 0
var hudshot_mode := false         # v0.83.2 主界面 HUD 静态抽帧核对（--hudshot）
var _hudshot_t := 0.0
var _hudshot_step := 0
var _hudshot_done := false
var _bagdemo_t := 0.0
var _bagdemo_step := 0
var _bagdemo_done := false
var gearshot_mode := false        # v0.73 近景存图核对粗麻背心/短裤（--gearshot）
var gatherbar_mode := false       # v0.74 采麻进度条连续走条 + 采麻动作相位对齐无头测试（--gatherbar）
var gatherbardemo_mode := false   # v0.74 采麻走条 + 相位对齐俯视角 HUD 演示（--gatherbardemo）
var _gb_t := 0.0
var _gb_step := 0
var _gear_step := 0
var _gear_t := 0.0
var _gear_done := false
var equipdemo_mode := false   # v0.77 8 个装备格子俯视角 HUD 演示（--equipdemo）
var _eq_t := 0.0
var _eq_step := 0
var _eq_done := false
var stationtest_mode := false   # v0.78 工作台制作系统无头测试（--station）
var stationdemo_mode := false   # v0.78 工作台制作俯视角 HUD 演示（--stationdemo）
var _stn_t := 0.0
var _stn_step := 0
var _stn_done := false
var _stations: Array = []
var _stations_by_kind: Dictionary = {}
var _near_station = null
# ———————————————— v0.88 迷雾系统（全局覆盖，无移动雾带；开局家园也有雾，点燃第一座篝火后驱散） ————————————————
var fogtest_mode := false            # --fogtest 无头测试
var fogdemo_mode := false            # --fogdemo 俯视角演示
var fog_campfire_lit := false        # 是否已有已点燃的篝火（家园从此无雾）
# —— v0.89 世界地图 / 划区生成局部地图 ——
var world_regions = null             # WorldRegionsScript 实例（划区数据，随存档保存）
var region_map: Node3D = null        # 当前所在局部地图节点（在营地时为 null）
var active_region_id := 0            # 0 = 营地·周边；其它 = 划区生成的局部地图
var _region_zombies: Array = []
var _region_return_pos := Vector3(0.0, 0.0, 14.0)
var _region_exit_cd := 0.0
var _m_key_was := false
var worldtest_mode := false          # --worldtest 世界地图/划区/局部地图无头测试
var worlddemo_mode := false          # --worlddemo 俯视角验收录屏演示
var fog_level_now := 0               # 玩家当前所在区域的雾浓度：0 无雾 / 2 雾线 / 3 浓雾
var fog_near_fire := false           # 玩家是否在已点燃篝火旁（3.4m 内）
var fog_hint_stage := 0              # 0 正常 / 1 轻度提示 / 2 重度提示
var _fog_hint_cd := 0.0
var _near_unlit_fire = null
var _fogd_t := 0.0
var _fogd_step := 0
var _fogd_done := false
# ———————————————— v0.84 存档读档 + 死亡掉落回收 ————————————————
var savetest_mode := false          # --savetest 无头测试
var savedemo_mode := false          # --savedemo 俯视角演示
var noisetest_mode := false          # --noisetest 噪音值无头测试
var noisedemo_mode := false          # --noisedemo 噪音值俯视角演示
const NOISE_HEAR := [0.0, 12.0, 21.0, 32.0]       # v0.85 各档传播半径（米，index=档位；照 2D 150/260/400px → 12/21/32m）
const NOISE_HORDE_SPAWN := [0, 0, 2, 6]           # 各档从远处叫来几只（0 = 只吸引，不刷）
var _noise_fired := 0                # 这一轮噪音已经触发到第几档
var noise_events := 0                # 触发过的噪音事件次数（测试用）
var _normal_play := false           # 正常游玩（无任何命令行演示开关）
var _any_user_flag := false
var _save_file := "user://zombie3d_save.json"
var _death_bags: Array = []         # 死亡掉落背包节点
# v0.86 拾取同步 2D 规范：地面掉落物走近高亮、按右下主键手动拾取；丧尸尸体滞留可搜（搜尸面板）
const Pickup3DScript := preload("res://scripts/pickup3d.gd")
const PICKUP_REACH := 1.80
const CORPSE_REACH := 2.00
const INTERACT_THREAT_R := 2.60
var _ground_pickups: Array = []     # 地上待拾取的 Pickup3D
# v0.86 拾取窗口上下文（明日之后式：先列出能拿的东西，再逐件拿或全部拾取）
var _loot_mode := ""                # "" / "corpse" / "ground" / "crate"
var _loot_corpse: Node = null
var _loot_crate: Node3D = null
var _loot_pickups: Array = []
var _loot_seq := 0
var _respawn_t := -1.0
var _play_secs := 0.0
var _save_timer := 0.0
var _sd_t := 0.0
var _sd_step := 0
var _sd_done := false
var _nd_t := 0.0
var _nd_step := 0
var _nd_done := false
const StationData := preload("res://scripts/stations3d.gd")
const StationScript := preload("res://scripts/station3d.gd")
const LootBagScript := preload("res://scripts/loot_bag3d.gd")
var attrdemo_mode := false   # v0.76 人物属性面板俯视角 HUD 演示（--attrdemo）
var attrtest_mode := false   # v0.76 人物属性无头测试（--attr）
var _at_t := 0.0
var _at_step := 0
var _at_done := false
var _gs_t := 0.0
var _gs_shots := []
var gs_portrait := false          # v0.83.6 --gearshot --portrait：头像近景
var _ud_step := 0
var _ud_t := 0.0
var _tb_t := 0.0
var _tb_stage := -1
var _tb_done := false
var _tb_stages := []
var _tc_t := 0.0
var _tc_idx := -1
var _tb_muzzle_start := -1
var _tb_uzi_shot_start := -1
var _tb_uzi_fired := 0
var _tb_uzi_mag_after_fire := -1  # 蹲下翻箱/缠绕绷带动画近景验收（--lootclose）
var _lc_t := 0.0
var _survival_core_on := false
var _survival_loot_on := false
var _crates: Array = []
var _sv_t := 0.0
var _sv_mask = {}
var _sv_stage := 0
var _sv_target_crate: Node3D = null
var _b_key_was := false
var _g_key_was := false
var _v_key_was := false
var _sfx_surv: Array = []
var _sfx_surv_idx := 0
var _surv_streams := {}
var _sv_stats := {"bandage_heals": 0, "food_heals": 0, "crafts": 0, "crates": 0}
var _mlock_t := 0.0
var _mlock_stage := 0
var _mlock_mask := 0
var _mlock_hits := 0
var _mlock_non_nearest := 0
var _sr_t := 0.0
var _sr_stage := 0
var _sr_mask := 0
var _sr_dummies: Array = []
var _sr_gizmo: Node3D
var _sr_fill_mat: StandardMaterial3D
var _sr_edge_mat: StandardMaterial3D
var _sr_ring: MeshInstance3D
var _sr_s1_hp: Dictionary = {}
var _mobgun_t := 0.0
var _gunpose_t := 0.0
var _topgun_t := 0.0
var _gun_step := 0
var _gun_targets: Array = []
var _topdown_stage := 0
var _zwalk_t := 0.0
var zomidle_mode := false   # 怪物待机姿态近景（--zomidle）
var mapdemo_mode := false   # v0.20 地图场景建模展示（--mapdemo）：无 HUD，镜头依次扫破屋/栅栏/树石
var _mapdemo_t := 0.0
var zomdemo_mode := false   # v0.19 怪物建模展示（--zomdemo）：无 HUD，镜头绕走尸/冲撞者近景扫一圈 + 挥抓动作
var _zomdemo_t := 0.0
var _zom_w: Zombie3D = null
var _zom_b: Zombie3D = null
var _zom_atk := 0
var topkick_mode := false    # v0.18 俯视角踢击演示（--topkick）：正式镜头 + HUD，跑向丧尸 → 蹬踢 → 后空翻落地退两步 → 丧尸趔趄退两步
var _topkick_t := 0.0
var _topkick_z: Zombie3D = null
var _topkick_started := false
var _topg_t := 0.0
var _topg_stage := 0
var _sfx_pick: AudioStreamPlayer
var _showcase_t := 0.0
var _showcase_atk := 1.0
const GATHER_T := 18.9   # 砍树/挖矿段起点
var _gather_stage := 0
var _gather_atk := 0.0
var _gather_t := 0.0
var _gather_started := false
var is_tree_ok := true
var _cam_pos := Vector3.ZERO
var _shake := 0.0
var _time := 0.0
var _tree_positions: Array = []
var _rock_positions: Array = []
var _trees: Array = []


func _ready() -> void:
	rng.seed = 20261229
	demo_mode = "--demo" in OS.get_cmdline_user_args()
	showcase_mode = "--showcase" in OS.get_cmdline_user_args()
	faceshot_mode = "--faceshot" in OS.get_cmdline_user_args()
	hairshot_mode = "--hairshot" in OS.get_cmdline_user_args()
	if "--hairshot2" in OS.get_cmdline_user_args():
		hairshot_mode = true
		_hair_t = 1.999
	if "--hairshot3" in OS.get_cmdline_user_args():
		hairshot_mode = true
		_hair_t = 3.999
	topmove_mode = "--topmove" in OS.get_cmdline_user_args()
	topgather_mode = "--topgather" in OS.get_cmdline_user_args()
	topidle_mode = "--topidle" in OS.get_cmdline_user_args()
	topcrouch_mode = "--topcrouch" in OS.get_cmdline_user_args()
	topslash_mode = "--topslash" in OS.get_cmdline_user_args()
	topkick_mode = "--topkick" in OS.get_cmdline_user_args()
	zomdemo_mode = "--zomdemo" in OS.get_cmdline_user_args()
	mapdemo_mode = "--mapdemo" in OS.get_cmdline_user_args()
	zomidle_mode = "--zomidle" in OS.get_cmdline_user_args()
	zomwalk_mode = "--zomwalk" in OS.get_cmdline_user_args()
	zomdown_mode = "--zomdown" in OS.get_cmdline_user_args()
	topdown_mode = "--topdown" in OS.get_cmdline_user_args()
	gunpose_mode = "--gunpose" in OS.get_cmdline_user_args()
	topgun_mode = "--topgun" in OS.get_cmdline_user_args()
	mobgun_mode = "--mobgun" in OS.get_cmdline_user_args() or "--mobgunclose" in OS.get_cmdline_user_args()
	slashrange_mode = "--slashrange" in OS.get_cmdline_user_args()
	mlock_mode = "--mlock" in OS.get_cmdline_user_args()
	mobgun_close = "--mobgunclose" in OS.get_cmdline_user_args()
	sgdemo_mode = "--sgdemo" in OS.get_cmdline_user_args() or "--sgclose" in OS.get_cmdline_user_args()
	sgdemo_close = "--sgclose" in OS.get_cmdline_user_args()
	survival_mode = "--survival" in OS.get_cmdline_user_args()
	lootclose_mode = "--lootclose" in OS.get_cmdline_user_args()
	toolb_mode = "--toolb" in OS.get_cmdline_user_args()
	toolclose_mode = "--toolclose" in OS.get_cmdline_user_args()
	uidemo_mode = "--uidemo" in OS.get_cmdline_user_args()
	geardemo_mode = "--geardemo" in OS.get_cmdline_user_args()
	geartest_mode = "--gear" in OS.get_cmdline_user_args()
	bagtest_mode = "--bag" in OS.get_cmdline_user_args()
	bagdemo_mode = "--bagdemo" in OS.get_cmdline_user_args()
	bagshot_mode = "--bagshot" in OS.get_cmdline_user_args()
	hudshot_mode = "--hudshot" in OS.get_cmdline_user_args()
	gearshot_mode = "--gearshot" in OS.get_cmdline_user_args()
	savetest_mode = "--savetest" in OS.get_cmdline_user_args()
	savedemo_mode = "--savedemo" in OS.get_cmdline_user_args()
	noisetest_mode = "--noisetest" in OS.get_cmdline_user_args()
	noisedemo_mode = "--noisedemo" in OS.get_cmdline_user_args()
	fogtest_mode = "--fogtest" in OS.get_cmdline_user_args()
	fogdemo_mode = "--fogdemo" in OS.get_cmdline_user_args()
	gatherbar_mode = "--gatherbar" in OS.get_cmdline_user_args()
	gatherbardemo_mode = "--gatherbardemo" in OS.get_cmdline_user_args()
	attrdemo_mode = "--attrdemo" in OS.get_cmdline_user_args()
	equipdemo_mode = "--equipdemo" in OS.get_cmdline_user_args()
	stationtest_mode = "--station" in OS.get_cmdline_user_args()
	stationdemo_mode = "--stationdemo" in OS.get_cmdline_user_args()
	attrtest_mode = "--attr" in OS.get_cmdline_user_args()
	topwalk_mode = "--topwalk" in OS.get_cmdline_user_args()
	zomlife_mode = "--zomlife" in OS.get_cmdline_user_args()
	builddemo_mode = "--builddemo" in OS.get_cmdline_user_args()
	buildtest_mode = "--build" in OS.get_cmdline_user_args()
	floortest_mode = "--floor" in OS.get_cmdline_user_args()
	floordemo_mode = "--floordemo" in OS.get_cmdline_user_args()
	goredemo_mode = "--goredemo" in OS.get_cmdline_user_args()
	goretest_mode = "--gore" in OS.get_cmdline_user_args()
	atmoshot_mode = "--atmoshot" in OS.get_cmdline_user_args()
	cratedemo_mode = "--cratedemo" in OS.get_cmdline_user_args()
	cardemo_mode = "--cardemo" in OS.get_cmdline_user_args()
	lightdemo_mode = "--lightdemo" in OS.get_cmdline_user_args()
	mapsweep_mode = "--mapsweep" in OS.get_cmdline_user_args()
	mapoverview_mode = "--mapoverview" in OS.get_cmdline_user_args()
	worldtest_mode = "--worldtest" in OS.get_cmdline_user_args()
	worlddemo_mode = "--worlddemo" in OS.get_cmdline_user_args()
	for _ma in OS.get_cmdline_user_args():
		if String(_ma).begins_with("--msfrom="):
			_ms_t = float(String(_ma).substr(9))
	_build_env()
	_build_ground()
	_build_roads_river()
	_build_grass()
	if mobgun_close or sgdemo_close:
		var gm := get_node_or_null("Grass")
		if gm != null:
			gm.visible = false
	_build_props()
	_build_wrecks()
	_build_searchlight()
	_build_scatter()
	_build_zone_places()
	_spawn_player()
	var _has_uf := false
	for _ua in OS.get_cmdline_user_args():
		if String(_ua).begins_with("--"):
			_has_uf = true
			break
	_any_user_flag = _has_uf
	if not _has_uf:
		_build_ambient_corpses()
	if not _has_uf or mapsweep_mode:
		_build_zone_life()
	if topkick_mode:
		# 沿土路往西 4.6m 处放一只普通游荡丧尸（不强制追击，玩家跑过去它才察觉）
		_topkick_z = spawn_zombie("walker", Vector3(-4.49, 0.0, -1.01), false)
	if topwalk_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		_tw_z = spawn_zombie("walker", Vector3(0.6, 0.0, -4.4), false)
		_tw_z.aggro_range = 0.0     # 先当没发现玩家：原地闲逛（拖步走）；4.5s 后再“发现”开始追人
		_tw_z.home = Vector3(0.6, 0.0, -4.4)
	if mapdemo_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.global_position = Vector3(44.0, 0.0, 44.0)
	if zomdemo_mode or zomidle_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.global_position = Vector3(0.0, 0.0, 12.0)
		_zom_w = spawn_zombie("walker", Vector3(-0.78, 0.0, -1.55), false)
		_zom_b = spawn_zombie("brute", Vector3(1.05, 0.0, -2.10), false)
		if _zom_w != null:
			_zom_w.player = null
			_zom_w.yaw = PI + 0.12
			_zom_w.rotation.y = _zom_w.yaw
			if _zom_w._bar != null:
				_zom_w._bar.visible = false
		if _zom_b != null:
			_zom_b.player = null
			_zom_b.yaw = PI - 0.25
			_zom_b.rotation.y = _zom_b.yaw
			if _zom_b._bar != null:
				_zom_b._bar.visible = false
	if topdown_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		_tw_z = spawn_zombie("walker", Vector3(0.55, 0.0, -2.15), false)
		if _tw_z != null:
			_tw_z.player = null
			_tw_z.yaw = PI
			_tw_z.rotation.y = PI
			if _tw_z._bar != null:
				_tw_z._bar.visible = false
	if gunpose_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.global_position = Vector3(0.0, 0.0, 14.0)
		player.model.equip_weapon("rifle")
		player.model.set_gun_aim(false)
	if topgun_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.model.equip_weapon("rifle")
		player.model.set_gun_aim(false)
		_top_spawn_wave(player.global_position, [Vector3(-1.5, 0.0, -4.5), Vector3(0.6, 0.0, -5.3), Vector3(-0.5, 0.0, -6.0)])
	if mobgun_mode:
		# 手机换弹/切枪演示：玩家保持真实非演示输入路径（由触屏摇杆/按钮字段驱动），正面摆靶子
		player.demo_control = false
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.model.equip_weapon("machete")
		player.model.set_gun_aim(false)
		_top_spawn_wave(player.global_position, [
			Vector3(-1.5, 0.0, -5.6), Vector3(0.8, 0.0, -6.6), Vector3(-0.4, 0.0, -7.8),
			Vector3(1.9, 0.0, -6.8), Vector3(-2.3, 0.0, -6.4), Vector3(0.2, 0.0, -9.4),
		])
		# 收尾近战段用的近处丧尸（稍后才刷）
	if sgdemo_mode:
		_gun_step = 0
		player.demo_control = false
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.model.equip_weapon("machete")
		player.model.set_gun_aim(false)
		_sg_spawn_pack([
			Vector3(-1.6, 0.0, -5.2), Vector3(0.3, 0.0, -6.0), Vector3(1.7, 0.0, -5.5),
			Vector3(-0.7, 0.0, -7.6), Vector3(2.6, 0.0, -7.8), Vector3(-2.6, 0.0, -7.2),
		])
	if zomdown_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.global_position = Vector3(0.0, 0.0, 14.0)
		_zom_w = spawn_zombie("walker", Vector3(0.0, 0.0, -2.0), false)
		if _zom_w != null:
			_zom_w.player = null
			_zom_w.yaw = PI
			_zom_w.rotation.y = PI
			if _zom_w._bar != null:
				_zom_w._bar.visible = false
	if zomwalk_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.global_position = Vector3(0.0, 0.0, 30.0)
		_zom_w = spawn_zombie("walker", Vector3(4.2, 0.0, -3.0), false)
		_zom_b = spawn_zombie("brute", Vector3(4.2, 0.0, -3.0), false)
		for z in [_zom_w, _zom_b]:
			z.player = null
			if z._bar != null:
				z._bar.visible = false
		_zom_b.visible = false
		_zom_w.model.run_ratio = 0.40
	_build_camera()
	_build_post_fx()
	fog_fx = FogFxScript.new()
	fog_fx.name = "FogFx"
	add_child(fog_fx)
	_build_dust()
	_build_hud()
	build_sys = BuildSysScript.new()
	build_sys.name = "BuildSystem"
	add_child(build_sys)
	build_sys.setup(player, cam, hud, self)
	player.height_provider = Callable(build_sys, "surface_height")
	hud.build_costs = BuildPieceScript.STATS
	if floordemo_mode:
		build_sys.demo_control_build = true
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
	if floortest_mode:
		call_deferred("_run_floor_test")
	if builddemo_mode:
		build_sys.demo_control_build = true
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
	if buildtest_mode:
		call_deferred("_run_build_test")
	if goredemo_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
	if atmoshot_mode or cratedemo_mode or cardemo_mode or lightdemo_mode or mapsweep_mode or mapoverview_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.demo_crouch = false
	if goretest_mode:
		call_deferred("_run_gore_test")
	if geartest_mode:
		call_deferred("_run_gear_test")
	if bagtest_mode:
		call_deferred("_run_bag_test")
	if gatherbar_mode:
		call_deferred("_run_gatherbar_test")
	if attrtest_mode:
		call_deferred("_run_attr_test")
	if stationtest_mode:
		call_deferred("_run_station_test")
	if slashrange_mode:
		_setup_slashrange()
	if mlock_mode:
		_setup_mlock()
	if mobgun_close or sgdemo_close or toolclose_mode:
		hud.visible = false
	if zomdemo_mode or mapdemo_mode or zomidle_mode or zomwalk_mode or zomdown_mode or gunpose_mode or mapoverview_mode:
		hud.visible = false
	if mapoverview_mode:
		_setup_mapoverview()
	if not showcase_mode:
		_sfx_pick = AudioStreamPlayer.new()
		_sfx_pick.stream = load("res://assets/audio/pickup.wav")
		_sfx_pick.volume_db = -6.0
		add_child(_sfx_pick)
		_setup_survival()
	if lootclose_mode:
		_setup_lootclose()
	if toolb_mode:
		_setup_toolb()
	if toolclose_mode:
		_setup_toolclose()
	if uidemo_mode:
		_setup_uidemo()
	if geardemo_mode:
		_setup_geardemo()
	if bagdemo_mode:
		_setup_bagdemo()
	if bagshot_mode:
		_setup_bagshot()
	if hudshot_mode:
		_setup_hudshot()
	if gatherbardemo_mode:
		_setup_gatherbardemo()
	if attrdemo_mode:
		_setup_attrdemo()
	if equipdemo_mode:
		_setup_equipdemo()
	if stationdemo_mode:
		_setup_stationdemo()
	if gearshot_mode:
		_setup_gearshot()
	if showcase_mode:
		hud.visible = false
		if "--gait" in OS.get_cmdline_user_args():
			_showcase_t = 8.0   # 预览用：直接跳到走/跑跟拍段
		if "--crouch" in OS.get_cmdline_user_args():
			_showcase_t = 12.0  # 预览用：直接跳到蹲伏段落
		if "--gather" in OS.get_cmdline_user_args():
			_showcase_t = 18.85  # 预览用：直接跳到砍树/挖矿段落
	_save_file = _resolve_save_path()
	_normal_play = not _any_user_flag and not showcase_mode
	_setup_save_load()
	_setup_noise()
	if savetest_mode:
		call_deferred("_run_save_test")
	if savedemo_mode:
		call_deferred("_setup_savedemo")
	if noisetest_mode:
		call_deferred("_run_noise_test")
	if fogtest_mode:
		call_deferred("_run_fog_test")
	if fogdemo_mode:
		call_deferred("_setup_fogdemo")
	if worldtest_mode:
		call_deferred("_run_world_test")
	if worlddemo_mode:
		_setup_worlddemo()
	if noisedemo_mode:
		call_deferred("_setup_noisedemo")
	if demo_mode:
		hud.title_alpha = 1.0
		var tw := create_tween()
		tw.tween_interval(1.5)
		tw.tween_property(hud, "title_alpha", 0.0, 0.9)
		demo = DemoBot.new()
		demo.name = "DemoBot"
		add_child(demo)
		demo.setup(self)


# —————————————————— 环境 ——————————————————

func _build_env() -> void:
	# v0.62 光线：黄昏入夜（蓝调时刻）——太阳只剩地平线上一线余烬，冷蓝环境光，厚尘霾，给探照灯留出明暗对比
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.034, 0.044, 0.078)
	sm.sky_horizon_color = Color(0.105, 0.125, 0.175)
	sm.sky_curve = 0.06
	sm.ground_bottom_color = Color(0.018, 0.020, 0.026)
	sm.ground_horizon_color = Color(0.055, 0.062, 0.078)
	sm.sun_angle_max = 6.0
	sm.sun_curve = 0.08
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# 环境光：冷蓝常量（不吃天空亮度），暗部压冷压深，和余烬暖光 + 冷白探照灯拉开冷暖三层
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.40, 0.51, 0.74)
	env.ambient_light_energy = 0.96
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.14
	env.tonemap_white = 4.2
	# 尘霾：远处泛暗黄褐雾，压住远景、拉开纵深
	env.fog_enabled = true
	env.fog_light_color = Color(0.085, 0.100, 0.130)
	env.fog_light_energy = 1.0
	env.fog_density = 0.013
	env.fog_sky_affect = 0.55
	we.environment = env
	we.name = "WorldEnv"
	add_child(we)
	_env = env

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(0.62, 0.70, 0.92)
	sun.light_energy = 0.60
	sun.rotation_degrees = Vector3(-23.0, -58.0, 0.0)   # 近乎贴地：余烬斜阳 + 很长的影子
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 1.4
	sun.shadow_opacity = 0.92
	add_child(sun)

	# 冷色逆光补灯（不投影）：暗面有冷边光，轮廓不再被均匀环境光糊平
	var fill := DirectionalLight3D.new()
	fill.name = "ColdFill"
	fill.light_color = Color(0.40, 0.54, 0.86)
	fill.light_energy = 0.34
	fill.rotation_degrees = Vector3(-46.0, 128.0, 0.0)
	fill.shadow_enabled = false
	add_child(fill)


# —— v0.58 后处理调色层（HUD 之下；GL Compatibility 没有 SSAO/Glow/色彩校正，用 2D 全屏 shader 做）——
func _build_post_fx() -> void:
	if has_node("PostFX") or DisplayServer.get_name() == "headless":
		return
	var layer := CanvasLayer.new()
	layer.name = "PostFX"
	layer.layer = 0   # HUD 是默认 layer=1，压在它下面，交互界面保持原色清晰
	add_child(layer)
	var rect := ColorRect.new()
	rect.name = "Grade"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1.0, 1.0, 1.0, 1.0)
	rect.anchor_left = 0.0
	rect.anchor_top = 0.0
	rect.anchor_right = 1.0
	rect.anchor_bottom = 1.0
	rect.offset_left = 0.0
	rect.offset_top = 0.0
	rect.offset_right = 0.0
	rect.offset_bottom = 0.0
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/post_grade.gdshader")
	rect.material = m
	layer.add_child(rect)


# —— v0.58 空气里的浮尘/灰烬微粒（跟着镜头，慢慢斜飘下落）——
func _build_dust() -> void:
	if cam == null or cam.has_node("DustMotes") or DisplayServer.get_name() == "headless":
		return
	var p := CPUParticles3D.new()
	p.name = "DustMotes"
	p.amount = 110
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.randomness = 0.6
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(10.5, 3.2, 7.0)
	p.position = Vector3(0.0, -6.8, -3.4)   # 相机局部：正好铺在俯视角画面区域
	p.direction = Vector3(0.7, -0.22, 0.4)
	p.spread = 55.0
	p.gravity = Vector3(0.10, -0.06, 0.05)
	p.initial_velocity_min = 0.10
	p.initial_velocity_max = 0.34
	p.scale_amount_min = 0.45
	p.scale_amount_max = 1.35
	var qm := QuadMesh.new()
	qm.size = Vector2(0.085, 0.085)
	p.mesh = qm
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.75, 1.0])
	grad.colors = PackedColorArray([
		Color(0.95, 0.86, 0.66, 0.0),
		Color(0.95, 0.86, 0.66, 0.50),
		Color(0.92, 0.82, 0.62, 0.42),
		Color(0.92, 0.82, 0.62, 0.0),
	])
	p.color_ramp = grad
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.billboard_keep_scale = true
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.vertex_color_use_as_albedo = true
	dm.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	dm.disable_receive_shadows = true
	dm.no_depth_test = false
	p.material_override = dm
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(p)


func _build_ground() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	var pm := PlaneMesh.new()
	pm.size = Vector2(WORLD_SIZE, WORLD_SIZE)
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground_waste.gdshader")
	mat.set_shader_parameter("albedo_tex", load("res://assets/tex/ground.png"))
	# v0.66 分区地表权重贴图（林地苔绿 / 采石灰粉 / 河滩泥）
	mat.set_shader_parameter("zone_tex", _make_zone_tex())
	mat.set_shader_parameter("use_zone", 1.0)
	mat.set_shader_parameter("zone_half", WorldMap3D.HALF)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(WORLD_SIZE, 2.0, WORLD_SIZE)
	cs.shape = bs
	cs.position = Vector3(0.0, -1.0, 0.0)
	body.add_child(cs)
	add_child(body)


func _dist_to_road(p: Vector2) -> float:
	return WorldMap3D.dist_to_road(p)


func _dist_to_track(p: Vector2) -> float:
	return WorldMap3D.dist_to_track(p)


func _build_grass() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var blade := CylinderMesh.new()
	blade.top_radius = 0.0
	blade.bottom_radius = 0.06
	blade.height = 0.30
	blade.radial_segments = 3
	blade.rings = 1
	mm.mesh = blade
	mm.instance_count = 8600
	var i := 0
	var guard := 0
	while i < mm.instance_count and guard < 140000:
		guard += 1
		var x := rng.randf_range(-58.0, 58.0)
		var z := rng.randf_range(-58.0, 52.0)
		if _dist_to_road(Vector2(x, z)) < 2.6:
			continue
		if _dist_to_track(Vector2(x, z)) < 1.5:
			continue
		if _near_wreck(x, z, 3.0) or _near_searchlight(x, z, 2.4):
			continue
		if WorldMap3D.in_gas_pad(Vector2(x, z)) or WorldMap3D.quarry_weight(Vector2(x, z)) > 0.35:
			continue
		if x > -16.5 and x < -7.5 and z > -14.0 and z < -8.0:
			continue
		var s := rng.randf_range(0.6, 1.5)
		var sy := rng.randf_range(0.7, 1.45) * s
		var b := Basis().rotated(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, sy, s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(x, 0.15 * sy, z)))
		var dry := rng.randf()
		var col: Color
		if dry < 0.16:
			col = Color(0.21, 0.16, 0.06).lerp(Color(0.28, 0.21, 0.085), rng.randf())
		else:
			col = Color(0.070, 0.100, 0.042).lerp(Color(0.155, 0.160, 0.070), rng.randf())
		mm.set_instance_color(i, col)
		i += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Grass"
	mmi.multimesh = mm
	var gmat := StandardMaterial3D.new()
	gmat.vertex_color_use_as_albedo = true
	gmat.albedo_color = Color(1.0, 1.0, 1.0)
	gmat.roughness = 1.0
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mmi.material_override = gmat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_build_grass_pool()


# v0.64 探照灯扫过的弧带里加密一波矮草：光压过来时草叶被照得发亮（抄参考里的亮草地）
func _build_grass_pool() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var blade := CylinderMesh.new()
	blade.top_radius = 0.0
	blade.bottom_radius = 0.042
	blade.height = 0.26
	blade.radial_segments = 3
	blade.rings = 1
	mm.mesh = blade
	var rg := RandomNumberGenerator.new()
	rg.seed = 90210
	var transforms: Array = []
	var colors: Array = []
	var guard := 0
	while transforms.size() < 5200 and guard < 90000:
		guard += 1
		var ang := rg.randf_range(-1.12, 1.12)      # 以塔心朝正南 ±64°
		var rad := rg.randf_range(2.0, 6.8)
		var x: float = SEARCHLIGHT_POS.x + sin(ang) * rad
		var z: float = SEARCHLIGHT_POS.z + cos(ang) * rad
		if _dist_to_road(Vector2(x, z)) < 2.3:
			continue
		if _near_wreck(x, z, 2.6):
			continue
		if Vector2(x - SEARCHLIGHT_POS.x, z - SEARCHLIGHT_POS.z).length() < 1.75:
			continue
		var sc := rg.randf_range(0.55, 1.25)
		var sy := rg.randf_range(0.75, 1.55) * sc
		var b := Basis().rotated(Vector3.UP, rg.randf_range(0.0, TAU)).scaled(Vector3(sc, sy, sc))
		transforms.append(Transform3D(b, Vector3(x, 0.13 * sy, z)))
		var dry := rg.randf()
		if dry < 0.13:
			colors.append(Color(0.30, 0.23, 0.09).lerp(Color(0.40, 0.31, 0.12), rg.randf()))
		else:
			colors.append(Color(0.105, 0.150, 0.055).lerp(Color(0.235, 0.235, 0.105), rg.randf()))
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GrassPool"
	mmi.multimesh = mm
	var gmat := StandardMaterial3D.new()
	gmat.vertex_color_use_as_albedo = true
	gmat.albedo_color = Color(1.0, 1.0, 1.0)
	gmat.roughness = 1.0
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mmi.material_override = gmat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# —————————————————— 破屋与栅栏 ——————————————————

func _add_box(center: Vector3, size: Vector3, col: Color, collide: bool = true, rot: Vector3 = Vector3.ZERO, rough: float = 0.95) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	mi.material_override = m
	mi.position = center
	mi.rotation = rot
	add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		body.add_child(cs)
		body.position = center
		body.rotation = rot
		add_child(body)
	return mi


var _prop_mats := {}


func _pmat(col: Color, rough: float = 0.95, metallic: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [col.to_html(false), rough, metallic]
	if not _prop_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metallic
		_prop_mats[key] = m
	return _prop_mats[key]


func _pmesh(parent: Node3D, mesh: Mesh, col: Color, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scale_: Vector3 = Vector3.ONE, rough: float = 0.95, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _pmat(col, rough)
	mi.position = pos
	mi.rotation = rot
	mi.scale = scale_
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _pbox(parent: Node3D, size: Vector3, col: Color, pos: Vector3, rot: Vector3 = Vector3.ZERO, bevel: float = 0.0, rough: float = 0.95) -> MeshInstance3D:
	if bevel > 0.0:
		return _pmesh(parent, ModelKit.chamfer_box(size, bevel), col, pos, rot, Vector3.ONE, rough)
	var bm := BoxMesh.new()
	bm.size = size
	return _pmesh(parent, bm, col, pos, rot, Vector3.ONE, rough)


func _psolid(center: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	body.position = center
	body.rotation = rot
	add_child(body)
	return body


# 木板墙：沿 axis 铺横向木板（每层高约 0.27，板厚 0.07，明暗交替、接缝错落），外加竖向立柱与顶梁
func _plank_wall(root: Node3D, along_x: bool, fixed: float, a0: float, a1: float, h: float, pal: Array, rp: RandomNumberGenerator, studs: bool = true) -> void:
	var length := a1 - a0
	var mid := (a0 + a1) * 0.5
	var rows := int(ceil(h / 0.27))
	var rh := h / float(rows)
	# 内芯（暗色背板，挡住板缝漏光）
	var core_size := Vector3(length, h - 0.04, 0.035) if along_x else Vector3(0.035, h - 0.04, length)
	var core_pos := Vector3(mid, h * 0.5, fixed) if along_x else Vector3(fixed, h * 0.5, mid)
	_pbox(root, core_size, Color(0.15, 0.11, 0.08), core_pos, Vector3.ZERO, 0.0, 1.0)
	for r in rows:
		var y := rh * (float(r) + 0.5)
		var split := rp.randf_range(0.35, 0.65)
		var segs := [[a0, a1]] if length < 1.5 else [[a0, lerpf(a0, a1, split)], [lerpf(a0, a1, split) + 0.02, a1]]
		for sg in segs:
			var sg0: float = sg[0]
			var sg1: float = sg[1]
			var sl := sg1 - sg0
			var col: Color = pal[rp.randi() % pal.size()]
			var th := rh - rp.randf_range(0.012, 0.03)
			var off := rp.randf_range(-0.016, 0.016)
			var tilt := rp.randf_range(-0.012, 0.012)
			var size := Vector3(sl, th, 0.085) if along_x else Vector3(0.085, th, sl)
			var pos := Vector3((sg0 + sg1) * 0.5, y + rp.randf_range(-0.01, 0.01), fixed + off) if along_x else Vector3(fixed + off, y + rp.randf_range(-0.01, 0.01), (sg0 + sg1) * 0.5)
			var rot := Vector3(0.0, 0.0, tilt) if along_x else Vector3(tilt, 0.0, 0.0)
			_pbox(root, size, col, pos, rot, 0.012)
	if studs:
		var n: int = maxi(2, int(round(length / 1.05)) + 1)
		for i in n:
			var t := float(i) / float(n - 1)
			var ap: float = clampf(lerpf(a0, a1, t), a0 + 0.06, a1 - 0.06)
			var sz := Vector3(0.13, h + 0.04, 0.15) if along_x else Vector3(0.15, h + 0.04, 0.13)
			var pp := Vector3(ap, h * 0.5 + 0.02, fixed) if along_x else Vector3(fixed, h * 0.5 + 0.02, ap)
			_pbox(root, sz, pal[1], pp, Vector3(0.0, 0.0, rp.randf_range(-0.01, 0.01)), 0.02)
	# 顶梁
	var cap_sz := Vector3(length + 0.16, 0.10, 0.18) if along_x else Vector3(0.18, 0.10, length + 0.16)
	var cap_pos := Vector3(mid, h + 0.03, fixed) if along_x else Vector3(fixed, h + 0.03, mid)
	_pbox(root, cap_sz, pal[1], cap_pos, Vector3.ZERO, 0.022)



func _build_props() -> void:
	var root := Node3D.new()
	root.name = "Props"
	add_child(root)
	var wood := Color(0.38, 0.29, 0.20)
	var wood_dk := Color(0.28, 0.21, 0.15)
	var wood_lt := Color(0.47, 0.37, 0.26)
	var wood_gy := Color(0.34, 0.31, 0.27)
	var rust := Color(0.35, 0.21, 0.15)
	var stone_c := Color(0.42, 0.41, 0.39)
	var rp := RandomNumberGenerator.new()
	rp.seed = 4242
	var pal := [wood, wood_dk.lerp(wood, 0.5), wood_lt, wood_gy]

	# ———————————— 破屋：中心 (-11.5, -11)，7×5 ————————————
	# 南墙（朝镜头，z=-8.5）：左段完整（-15.0~-12.7），右段塌了剩 1.45 高（-10.9~-8.0），门洞留 -12.7~-10.9
	_plank_wall(root, true, -8.5, -15.0, -12.75, 2.5, pal, rp)
	_plank_wall(root, true, -8.5, -10.85, -8.0, 1.45, pal, rp)
	_psolid(Vector3(-13.85, 1.25, -8.5), Vector3(2.3, 2.5, 0.22))
	_psolid(Vector3(-9.45, 0.725, -8.5), Vector3(2.9, 1.45, 0.22))
	# 门框柱 + 歪靠的门板（半掩，斜倚南墙内侧，不挡路）
	for dx in [-12.62, -10.98]:
		_pbox(root, Vector3(0.16, 2.62, 0.20), wood_dk, Vector3(dx, 1.31, -8.5), Vector3(0.0, 0.0, rp.randf_range(-0.03, 0.03)), 0.025)
	_pbox(root, Vector3(1.74, 0.16, 0.22), wood_dk, Vector3(-11.8, 2.66, -8.5), Vector3.ZERO, 0.025)
	_pbox(root, Vector3(0.78, 1.95, 0.06), wood_lt, Vector3(-13.02, 0.98, -8.92), Vector3(0.06, 0.0, 0.06), 0.018)
	_pbox(root, Vector3(0.06, 1.3, 0.06), wood_dk, Vector3(-12.95, 1.0, -8.86), Vector3(0.06, 0.0, 0.06), 0.014)
	# 塌掉的南墙右段：顶口断口参差（两块斜断板）
	_pbox(root, Vector3(0.55, 0.07, 0.10), wood_lt, Vector3(-9.05, 1.56, -8.5), Vector3(0.0, 0.05, 0.42), 0.016)
	_pbox(root, Vector3(0.42, 0.07, 0.10), wood, Vector3(-8.42, 1.50, -8.5), Vector3(0.0, -0.04, -0.30), 0.016)

	# 北墙（z=-13.5）：-15.0~-11.3 完整、-11.3~-9.9 剩矮墙、-9.9~-8.0 塌空（留出可穿行的缺口，与旧碰撞一致）
	_plank_wall(root, true, -13.5, -15.0, -11.3, 2.5, pal, rp)
	_plank_wall(root, true, -13.5, -11.3, -9.9, 1.3, pal, rp)
	_psolid(Vector3(-13.3, 1.25, -13.5), Vector3(3.6, 2.5, 0.22))
	_pbox(root, Vector3(0.5, 0.07, 0.10), wood_lt, Vector3(-9.72, 1.40, -13.5), Vector3(0.0, 0.03, -0.38), 0.016)
	_pbox(root, Vector3(0.36, 0.07, 0.10), wood, Vector3(-9.98, 1.36, -13.5), Vector3(0.0, -0.04, 0.30), 0.016)
	_psolid(Vector3(-10.6, 0.65, -13.5), Vector3(1.4, 1.3, 0.22))

	# 西墙（x=-15.0，z -13.5~-8.5）完整；墙上留一扇钉死的小窗
	_plank_wall(root, false, -15.0, -13.5, -8.5, 2.5, pal, rp)
	_psolid(Vector3(-15.0, 1.25, -11.0), Vector3(0.22, 2.5, 5.0))
	_window_unit(root, Vector3(-15.07, 1.55, -11.0), 0.86, 0.80, false, wood_dk, wood_gy, rust)
	# 东墙（x=-8.0，z -13.5~-8.5）高 2.1，破了一扇窗洞（塞了块歪木板）
	_plank_wall(root, false, -8.0, -13.5, -8.5, 2.1, pal, rp)
	_psolid(Vector3(-8.0, 1.05, -11.0), Vector3(0.22, 2.1, 5.0))
	_window_unit(root, Vector3(-7.93, 1.35, -11.0), 0.95, 0.78, true, wood_dk, Color(0.07, 0.07, 0.06), rust)

	# 四角立柱（略高出墙顶）
	for cx in [-15.0, -8.0]:
		for cz in [-13.5, -8.5]:
			var hh := 2.72 if cx < -12.0 else 2.38
			_pbox(root, Vector3(0.19, hh, 0.19), wood_dk, Vector3(cx, hh * 0.5, cz), Vector3.ZERO, 0.032)

	# 屋顶：脊檩 + 斜椽 + 西坡剩余屋面板（东半已塌，只剩一截挂在脊上的断板和几根光椽）
	_pbox(root, Vector3(0.14, 0.15, 5.4), wood_dk, Vector3(-11.1, 2.98, -11.0), Vector3.ZERO, 0.028)
	for i in 4:
		var rz := -13.1 + float(i) * 1.4
		# 西坡椽
		_pbox(root, Vector3(4.3, 0.10, 0.13), wood_dk, Vector3(-13.15, 2.64, rz), Vector3(0.0, 0.0, 0.27), 0.022)
		# 东坡残椽（只到一半就断掉）
		_pbox(root, Vector3(2.1, 0.10, 0.13), wood, Vector3(-10.0, 2.72, rz), Vector3(0.0, 0.0, -0.28 + rp.randf_range(-0.05, 0.05)), 0.022)
	# 西坡屋面板（4 排木板，略微歪斜、带错缝）
	var roof_pal := [wood_lt, wood, wood_gy, wood_lt.lightened(0.05)]
	for i in 4:
		var ry2 := -13.15 + float(i) * 1.10
		for j in 3:
			var rx := -14.55 + float(j) * 1.12
			var rcol: Color = roof_pal[(i + j) % roof_pal.size()]
			if i == 3 and j == 2:
				continue   # 缺一块，透光能看到里面
			_pbox(root, Vector3(1.12, 0.07, 1.08), rcol, Vector3(rx, 2.62 + (rx + 15.0) * 0.265, ry2 + rp.randf_range(-0.02, 0.02)),
				Vector3(0.0, rp.randf_range(-0.02, 0.02), 0.265 + rp.randf_range(-0.02, 0.02)), 0.016)
	# 东坡挂在脊上的两截断屋面板 + 一块滑落在屋外的
	_pbox(root, Vector3(1.25, 0.07, 0.9), wood_lt, Vector3(-10.45, 2.78, -12.55), Vector3(0.04, 0.06, -0.34), 0.016)
	_pbox(root, Vector3(0.95, 0.07, 0.75), wood, Vector3(-9.85, 2.62, -10.15), Vector3(-0.05, -0.12, -0.52), 0.016)
	_pbox(root, Vector3(1.3, 0.07, 0.85), wood_gy, Vector3(-7.05, 0.10, -9.3), Vector3(0.02, 0.55, 0.03), 0.016)

	# 屋里：木箱 + 木桶 + 靠西墙的木架 + 倒扣的桶
	_crate(root, Vector3(-13.55, 0.0, -11.55), 0.92, 0.3, wood_lt, wood_dk)
	_barrel(root, Vector3(-12.25, 0.0, -12.45), 0.37, 1.0, wood, wood_dk, rust)
	_barrel(root, Vector3(-14.25, 0.0, -12.35), 0.33, 0.86, wood_gy, wood_dk, rust)
	# 木架（西墙内侧，两层板 + 两个斜撑）
	_pbox(root, Vector3(0.46, 0.05, 1.5), wood_lt, Vector3(-14.55, 1.35, -10.7), Vector3.ZERO, 0.014)
	_pbox(root, Vector3(0.44, 0.05, 1.5), wood_gy, Vector3(-14.56, 0.82, -10.7), Vector3.ZERO, 0.014)
	for sz in [-11.35, -10.05]:
		_pbox(root, Vector3(0.06, 1.45, 0.10), wood_dk, Vector3(-14.72, 0.72, sz), Vector3.ZERO, 0.016)
		_pbox(root, Vector3(0.38, 0.06, 0.06), wood_dk, Vector3(-14.58, 0.44, sz), Vector3(0.0, 0.0, -0.78), 0.012)
	# 架上的小罐
	_pbox(root, Vector3(0.2, 0.24, 0.2), Color(0.30, 0.33, 0.34), Vector3(-14.56, 1.50, -10.35), Vector3(0.0, 0.3, 0.0), 0.03)
	_pbox(root, Vector3(0.24, 0.5, 0.3), Color(0.42, 0.32, 0.20), Vector3(-14.56, 0.57, -11.05), Vector3(0.0, -0.15, 0.0), 0.03)

	# 屋外瓦砾：北面塌口/东南角散落的石块与碎木板
	var rubble := [
		[Vector3(-9.4, 0.10, -13.9), 0.24], [Vector3(-8.9, 0.08, -13.2), 0.20], [Vector3(-9.75, 0.07, -12.9), 0.17],
		[Vector3(-7.55, 0.10, -8.95), 0.22], [Vector3(-8.05, 0.06, -7.7), 0.16], [Vector3(-7.7, 0.05, -8.2), 0.13],
		[Vector3(-15.45, 0.06, -9.4), 0.15],
	]
	for rb in rubble:
		_pmesh(root, FX3D.faceted_sphere(float(rb[1]), 5, 3, 0.28), stone_c, rb[0], Vector3(rp.randf_range(0.0, 3.0), rp.randf_range(0.0, TAU), rp.randf_range(0.0, 3.0)), Vector3(1.0, 0.7, 0.9), 0.98)
	_pbox(root, Vector3(0.9, 0.06, 0.16), wood_lt, Vector3(-8.3, 0.06, -7.75), Vector3(0.03, 0.5, 0.05), 0.014)
	_pbox(root, Vector3(0.7, 0.06, 0.14), wood, Vector3(-9.1, 0.09, -14.2), Vector3(0.02, -0.4, 0.12), 0.014)

	# ———————————— 木栅栏：右侧一排（x=10.5，z 从 -12 到 -3）————————————
	var fx := 10.5
	for k in 7:
		var fz := -12.0 + float(k) * 1.5
		var tilt := Vector3(rp.randf_range(-0.05, 0.05), rp.randf_range(0.0, 0.6), rp.randf_range(-0.05, 0.05))
		var ph := 1.22 + rp.randf_range(-0.06, 0.08)
		_fence_post(root, Vector3(fx, 0.0, fz), ph, tilt, wood_dk, wood_gy, stone_c, rp)
	# 两道横杆：按柱距分段，带轻微下坠/歪斜；其中一段上杆断落斜挂
	for k in 6:
		var z0 := -12.0 + float(k) * 1.5
		var zc := z0 + 0.75
		if k == 4:
			# 断掉的上杆：右端垂到地上
			_pbox(root, Vector3(0.06, 0.11, 1.52), wood, Vector3(fx + 0.02, 0.66, zc), Vector3(0.62, 0.0, 0.0), 0.018)
		else:
			_pbox(root, Vector3(0.06, 0.11, 1.54), pal[k % 2 + 1], Vector3(fx, 0.88 + rp.randf_range(-0.02, 0.02), zc), Vector3(rp.randf_range(-0.012, 0.012), 0.0, 0.0), 0.018)
		_pbox(root, Vector3(0.06, 0.11, 1.54), pal[(k + 1) % 2 + 1], Vector3(fx, 0.46 + rp.randf_range(-0.015, 0.015), zc), Vector3(rp.randf_range(-0.012, 0.012), 0.0, 0.0), 0.018)
	_psolid(Vector3(fx, 0.88, -7.5), Vector3(0.10, 0.14, 9.2))
	_psolid(Vector3(fx, 0.46, -7.5), Vector3(0.10, 0.14, 9.2))


# 小窗：外框 4 根 + 十字窗棂 + 深色窗洞（broken=true 时木板斜钉封窗）
func _window_unit(root: Node3D, pos: Vector3, w: float, h: float, along_x: bool, frame_c: Color, inner_c: Color, nail_c: Color) -> void:
	var size_x := Vector3(w + 0.24, h + 0.24, 0.08) if along_x else Vector3(0.08, h + 0.24, w + 0.24)
	_pbox(root, size_x, inner_c, pos, Vector3.ZERO, 0.0, 1.0)
	var sides := [
		[Vector3(w + 0.26, 0.09, 0.13), Vector3(0.0, h * 0.5 + 0.075, 0.0)],
		[Vector3(w + 0.26, 0.09, 0.13), Vector3(0.0, -h * 0.5 - 0.075, 0.0)],
		[Vector3(0.10, h + 0.26, 0.13), Vector3(-w * 0.5 - 0.06, 0.0, 0.0)],
		[Vector3(0.10, h + 0.26, 0.13), Vector3(w * 0.5 + 0.06, 0.0, 0.0)],
	]
	for sd in sides:
		var sz: Vector3 = sd[0]
		if not along_x:
			sz = Vector3(sz.z, sz.y, sz.x)
		_pbox(root, sz, frame_c, pos + sd[1], Vector3.ZERO, 0.02)
	# 十字窗棂
	if along_x:
		_pbox(root, Vector3(0.05, h, 0.06), frame_c, pos + Vector3(0.0, 0.0, 0.03), Vector3.ZERO, 0.012)
		_pbox(root, Vector3(w, 0.05, 0.06), frame_c, pos + Vector3(0.0, 0.0, 0.03), Vector3.ZERO, 0.012)
	else:
		_pbox(root, Vector3(0.06, h, 0.05), frame_c, pos + Vector3(0.03 if along_x else -0.03, 0.0, 0.0), Vector3.ZERO, 0.012)
		_pbox(root, Vector3(0.06, 0.05, w), frame_c, pos, Vector3.ZERO, 0.012)
	# 封窗斜木板 + 两颗钉
	_pbox(root, Vector3(0.09, 0.07, w * 1.05) if along_x else Vector3(w * 1.05, 0.07, 0.09), nail_c.lerp(Color(0.5, 0.4, 0.28), 0.6),
		pos + (Vector3(0.0, 0.08, 0.07) if along_x else Vector3(-0.07, 0.08, 0.0)), Vector3(0.0, 0.0, 0.24) if along_x else Vector3(0.24, 0.0, 0.0), 0.016)


# 木箱：倒角箱体 + 四角包边 + 上下横档
func _crate(root: Node3D, base: Vector3, s: float, yaw: float, col: Color, edge: Color) -> void:
	var c := base + Vector3(0.0, s * 0.5, 0.0)
	_pbox(root, Vector3(s, s, s), col, c, Vector3(0.0, yaw, 0.0), 0.035)
	_pbox(root, Vector3(s + 0.04, 0.10, s + 0.04), edge, c + Vector3(0.0, s * 0.42, 0.0), Vector3(0.0, yaw, 0.0), 0.02)
	_pbox(root, Vector3(s + 0.04, 0.10, s + 0.04), edge, c + Vector3(0.0, -s * 0.42, 0.0), Vector3(0.0, yaw, 0.0), 0.02)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var lx: float = sx * s * 0.5
			var lz: float = sz * s * 0.5
			var rp2: float = lx * cos(yaw) + lz * sin(yaw)
			var rz2: float = -lx * sin(yaw) + lz * cos(yaw)
			_pbox(root, Vector3(0.08, s + 0.02, 0.08), edge, c + Vector3(rp2 * 1.0, 0.0, rz2 * 1.0), Vector3(0.0, yaw, 0.0), 0.016)
	_psolid(c, Vector3(s, s, s), Vector3(0.0, yaw, 0.0))


# 木桶：中间鼓两头的放样桶身 + 两道铁箍
func _barrel(root: Node3D, base: Vector3, r: float, h: float, col: Color, col_dk: Color, hoop_c: Color) -> void:
	var body := _pmesh(root, ModelKit.loft([
		Vector4(0.0, 0.0, 0.0, 0.0),
		Vector4(r * 0.86, r * 0.86, 0.0, 0.0),
		Vector4(r * 0.96, r * 0.96, h * 0.16, 0.0),
		Vector4(r * 1.06, r * 1.06, h * 0.50, 0.0),
		Vector4(r * 0.96, r * 0.96, h * 0.84, 0.0),
		Vector4(r * 0.84, r * 0.84, h, 0.0),
		Vector4(0.0, 0.0, h, 0.0),
	], 14), col, base, Vector3.ZERO, Vector3.ONE, 0.96)
	_pmesh(root, ModelKit.loft([
		Vector4(0.0, 0.0, 0.0, 0.0),
		Vector4(r * 1.0, r * 1.0, 0.0, 0.0),
		Vector4(r * 1.0, r * 1.0, 0.05, 0.0),
		Vector4(0.0, 0.0, 0.05, 0.0),
	], 14), col_dk, base + Vector3(0.0, h, 0.0), Vector3.ZERO, Vector3.ONE, 1.0)
	for hy in [0.20, 0.80]:
		var rr := r * (1.01 + 0.05 * sin(float(hy)))
		_pmesh(root, ModelKit.loft([
			Vector4(0.0, 0.0, 0.0, 0.0),
			Vector4(rr + 0.012, rr + 0.012, 0.0, 0.0),
			Vector4(rr + 0.012, rr + 0.012, 0.055, 0.0),
			Vector4(0.0, 0.0, 0.055, 0.0),
		], 14), hoop_c, base + Vector3(0.0, h * float(hy) - 0.027, 0.0), Vector3.ZERO, Vector3.ONE, 0.7)


# 栅栏柱：下粗上细、顶部削成斜尖的放样木桩 + 底部碎石围一圈
func _fence_post(root: Node3D, base: Vector3, h: float, tilt: Vector3, col: Color, col_lt: Color, stone_c: Color, rp: RandomNumberGenerator) -> void:
	_pmesh(root, ModelKit.loft([
		Vector4(0.0, 0.0, 0.0, 0.0),
		Vector4(0.105, 0.105, 0.0, 0.0),
		Vector4(0.095, 0.095, 0.16, 0.0),
		Vector4(0.085, 0.085, h - 0.10, 0.0),
		Vector4(0.075, 0.075, h, 0.0),
		Vector4(0.0, 0.0, h + 0.07, 0.0),
	], 9), col, base, tilt, Vector3.ONE, 0.97)
	# 木纹竖条（浅色一侧，让柱子不是光溜溜一根）
	_pmesh(root, ModelKit.chamfer_box(Vector3(0.035, h * 0.62, 0.02), 0.008), col_lt, base + Vector3(0.075, h * 0.42, 0.04), tilt, Vector3.ONE, 0.95)
	for i in 3:
		var a := float(i) * 2.1 + rp.randf_range(0.0, 1.0)
		_pmesh(root, FX3D.faceted_sphere(0.075, 5, 2, 0.25), stone_c, base + Vector3(cos(a) * 0.13, 0.04, sin(a) * 0.13), Vector3(0.0, a, 0.0), Vector3(1.1, 0.7, 0.9), 0.98)


# —————————————————— 树 / 石 散布 ——————————————————

func _in_clearing(x: float, z: float) -> bool:
	return x > -2.5 and x < 11.5 and z > -12.5 and z < 4.5


func _in_shack_zone(x: float, z: float) -> bool:
	return x > -17.0 and x < -7.0 and z > -15.5 and z < -7.3


func _far_from(arr: Array, p: Vector3, min_d: float) -> bool:
	for q in arr:
		if Vector2(p.x - q.x, p.z - q.z).length() < min_d:
			return false
	return true


func _spawn_tree(pos: Vector3, seed_val: int, s: float = 1.0) -> ResourceNode3D:
	var t := ResourceNode3D.new()
	t.setup("tree", seed_val, s)
	t.position = pos
	add_child(t)
	t.collected.connect(_on_collected)
	t.impact.connect(_on_resource_impact)
	_tree_positions.append(pos)
	_trees.append(t)
	return t


func _spawn_rock(pos: Vector3, seed_val: int, s: float = 1.0) -> ResourceNode3D:
	var r := ResourceNode3D.new()
	r.setup("rock", seed_val, s)
	r.position = pos
	add_child(r)
	r.collected.connect(_on_collected)
	r.impact.connect(_on_resource_impact)
	_rock_positions.append(pos)
	return r


func _spawn_hemp(pos: Vector3, seed_val: int, s: float = 1.0) -> ResourceNode3D:
	var r := ResourceNode3D.new()
	r.setup("hemp", seed_val, s)
	r.position = pos
	add_child(r)
	r.collected.connect(_on_collected)
	r.impact.connect(_on_resource_impact)
	return r

# —————————————————— v0.61 废弃车 ——————————————————

func _near_wreck(x: float, z: float, rad: float) -> bool:
	for w in WRECK_SPOTS:
		if Vector2(x - float(w[0]), z - float(w[1])).length() < rad:
			return true
	return false


# 最近一段道路的切线方向（沿路摆车用）
func _road_dir_at(x: float, z: float) -> Vector2:
	return WorldMap3D.road_dir_at(x, z)


func _spawn_wreck(pos: Vector3, style: int, yaw_deg: float, seed_v: int, s: float = 1.0) -> Node3D:
	var c: Node3D = WreckCarScript.new()
	add_child(c)
	c.global_position = Vector3(pos.x, 0.0, pos.z)
	var yaw := 0.0
	if yaw_deg >= 900.0:
		# 沿路方向：车头(-Z)对齐道路切线，再按 seed 歪一点点头尾，像抛锚/被撞歪
		var dir := _road_dir_at(pos.x, pos.z)
		yaw = atan2(-dir.x, -dir.y) + deg_to_rad((float(seed_v % 7) - 3.0) * 3.5)
	else:
		yaw = deg_to_rad(yaw_deg)
	c.rotation.y = yaw
	c.setup_car(seed_v, style)
	c.scale = Vector3.ONE * s
	return c


func _build_wrecks() -> void:
	for w in WRECK_SPOTS:
		_spawn_wreck(Vector3(float(w[0]), 0.0, float(w[1])), int(w[2]), float(w[3]), int(w[4]), float(w[5]))


# —————————————————— v0.62 探照灯 ——————————————————

func _build_searchlight() -> void:
	searchlight = SearchLightScript.new()
	searchlight.name = "SearchLight"
	add_child(searchlight)
	searchlight.setup(SEARCHLIGHT_POS, SEARCHLIGHT_YAW, 7, SEARCHLIGHT_SWEEP, SEARCHLIGHT_PERIOD)
	# 塔脚碰撞（玩家/丧尸走不过去）
	_psolid(SEARCHLIGHT_POS + Vector3(0.0, 1.35, 0.0), Vector3(1.55, 2.7, 1.55))


func _near_searchlight(x: float, z: float, rad: float) -> bool:
	return Vector2(x - SEARCHLIGHT_POS.x, z - SEARCHLIGHT_POS.z).length() < rad


func _build_scatter() -> void:
	# 树丛
	var clusters := [
		[Vector3(-17.0, 0.0, -17.0), 10, 7.5],
		[Vector3(16.0, 0.0, -19.0), 9, 7.0],
		[Vector3(-22.0, 0.0, -2.0), 8, 6.5],
		[Vector3(21.0, 0.0, -5.0), 8, 6.5],
		[Vector3(-14.0, 0.0, 13.0), 7, 7.0],
		[Vector3(15.0, 0.0, 13.0), 8, 7.5],
		[Vector3(-2.0, 0.0, -26.0), 10, 9.0],
		[Vector3(26.0, 0.0, 17.0), 5, 6.0],
	]
	var seed_counter := 1
	for cl in clusters:
		var center: Vector3 = cl[0]
		var count: int = cl[1]
		var radius: float = cl[2]
		var placed := 0
		var tries := 0
		while placed < count and tries < 200:
			tries += 1
			var ang := rng.randf_range(0.0, TAU)
			var rr := sqrt(rng.randf()) * radius
			var x := center.x + cos(ang) * rr
			var z := center.z + sin(ang) * rr
			if absf(x) > 44.0 or absf(z) > 44.0 or _in_clearing(x, z) or _in_shack_zone(x, z) or _near_wreck(x, z, 3.7) or _near_searchlight(x, z, 3.2):
				continue
			if _dist_to_track(Vector2(x, z)) < 3.0:
				continue
			var p := Vector3(x, 0.0, z)
			if not _far_from(_tree_positions, p, 2.7):
				continue
			_spawn_tree(p, 100 + seed_counter, rng.randf_range(0.85, 1.28))
			seed_counter += 1
			placed += 1

	# 路边零散的树
	var extra := 0
	var tries2 := 0
	while extra < 10 and tries2 < 300:
		tries2 += 1
		var x2 := rng.randf_range(-40.0, 40.0)
		var z2 := rng.randf_range(-40.0, 30.0)
		if _in_clearing(x2, z2) or _in_shack_zone(x2, z2) or _near_wreck(x2, z2, 3.5) or _near_searchlight(x2, z2, 3.2):
			continue
		if _dist_to_track(Vector2(x2, z2)) < 2.4:
			continue
		var dr := _dist_to_road(Vector2(x2, z2))
		if dr < 3.2 or dr > 9.0:
			continue
		var p2 := Vector3(x2, 0.0, z2)
		if not _far_from(_tree_positions, p2, 3.0):
			continue
		_spawn_tree(p2, 100 + seed_counter, rng.randf_range(0.85, 1.25))
		seed_counter += 1
		extra += 1

	# 石头
	var rocks := 0
	var tries3 := 0
	while rocks < 22 and tries3 < 500:
		tries3 += 1
		var x3 := rng.randf_range(-38.0, 38.0)
		var z3 := rng.randf_range(-38.0, 30.0)
		if _in_clearing(x3, z3) or _in_shack_zone(x3, z3) or _near_wreck(x3, z3, 3.0) or _near_searchlight(x3, z3, 3.0):
			continue
		if _dist_to_track(Vector2(x3, z3)) < 2.2:
			continue
		var p3 := Vector3(x3, 0.0, z3)
		if not _far_from(_tree_positions, p3, 2.2) or not _far_from(_rock_positions, p3, 3.0):
			continue
		if _dist_to_road(Vector2(x3, z3)) < 3.0:
			continue
		_spawn_rock(p3, 500 + rocks, rng.randf_range(0.75, 1.35))
		rocks += 1

	# 演示用：正前方的树 + 右前方的石
	tree_demo = _spawn_tree(Vector3(1.6, 0.0, -7.6), 701, 1.0)
	rock_demo = _spawn_rock(Vector3(7.0, 0.0, -5.4), 702, 1.0)
	# 麻丛（采麻掉布料 → 2 布料做 1 绷带闭环）；避开补给箱 2.15m 自动搜刮圈
	var hemp_pts := [
		Vector2(-2.6, -5.4), Vector2(-4.8, -8.6), Vector2(4.9, -14.6), Vector2(-6.2, -2.6),
		Vector2(4.6, -4.4), Vector2(6.8, -2.2), Vector2(-9.4, -11.8), Vector2(10.6, -13.4),
		Vector2(-12.6, -5.6), Vector2(13.8, -3.8), Vector2(-10.8, 5.8), Vector2(7.8, 10.2),
		Vector2(-16.4, 3.4), Vector2(18.2, -9.4),
	]
	for i in hemp_pts.size():
		if _near_wreck(hemp_pts[i].x, hemp_pts[i].y, 1.6) or _near_searchlight(hemp_pts[i].x, hemp_pts[i].y, 2.2):
			continue
		_spawn_hemp(Vector3(hemp_pts[i].x, 0.0, hemp_pts[i].y), 810 + i, 1.0)


# —————————————————— 玩家 / 镜头 / HUD ——————————————————

func _spawn_player() -> void:
	player = Player3D.new()
	player.name = "Player"
	add_child(player)
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.rotation.y = 0.0
	player.yaw = 0.0
	player.bound_min = WorldMap3D.BOUNDS_MIN
	player.bound_max = WorldMap3D.BOUNDS_MAX
	_cam_pos = player.global_position + CAM_OFFSET
	if not demo_mode:
		player.demo_control = true   # 非演示时不接管控制，这里只是占位；下面改回 false
		player.demo_control = false


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.fov = 40.0
	cam.near = 0.5
	cam.far = 140.0
	add_child(cam)
	cam.global_position = _cam_pos
	cam.look_at(player.global_position + Vector3(0.0, CAM_LOOK_Y, 0.0), Vector3.UP)
	cam.current = true


func _build_hud() -> void:
	hud = Hud3D.new()
	hud.name = "Hud"
	add_child(hud)
	if world_regions == null:
		world_regions = WorldRegionsScript.new()
	hud.world_ref = world_regions
	player.hp_changed.connect(_on_hp_changed)
	player.inv_changed.connect(_on_inv_changed)
	player.hurt.connect(_on_player_hurt)
	if not player.interact_used.is_connected(_on_player_interact):
		player.interact_used.connect(_on_player_interact)
	hud.set_hp(player.hp, Player3D.MAX_HP)
	hud.set_inv(player.inv)
	hud.player = player
	if cam != null:
		hud.cam = cam
	if not hud.ui_action.is_connected(_on_hud_action):
		hud.ui_action.connect(_on_hud_action)
	if not player.model.notice.is_connected(hud.show_toast):
		player.model.notice.connect(hud.show_toast)


func _on_hp_changed(h: float, m: float) -> void:
	hud.set_hp(h, m)


func _on_inv_changed(inv: Dictionary) -> void:
	hud.set_inv(inv)


func _on_player_hurt() -> void:
	hud.flash_hurt()
	_shake = 1.0


func _on_resource_impact(_pos: Vector3, strength: float) -> void:
	_shake = maxf(_shake, strength)


func _res_label(kind: String, n: int) -> String:
	if kind == "wood":
		return "+%d 木材" % n
	if kind == "crystal":
		return "+%d 稀有矿" % n
	if kind == "cloth":
		return "+%d 布料" % n
	if kind == "stone":
		return "+%d 石头" % n
	return "+%d %s" % [n, String(Player3D.ITEM_NAMES.get(kind, kind))]


# 掉落生成 → 弹出落地 → 飞向角色拾取 → 入包 + 飘字“+资源×N”（v0.15）
func _on_collected(kind: String, amount: int, pos: Vector3) -> void:
	if player == null:
		return
	player.add_prof("gather", 10 + amount * 5)   # v0.83.5 三维：采集完成涨采集熟练度
	var landed := [0]
	for i in amount:
		var cb := func() -> void:
			player.add_item(kind, 1)
			if _sfx_pick != null:
				_sfx_pick.play()
			landed[0] += 1
			if landed[0] >= amount:
				var col := Color(0.86, 0.95, 0.66)
				if kind == "crystal":
					col = Color(0.66, 0.94, 1.0)
				elif kind == "stone":
					col = Color(0.86, 0.90, 0.96)
				FX3D.spawn_number(self, player.global_position + Vector3(0.0, 2.05, 0.0), _res_label(kind, amount), col, hud.font, 58)
		FX3D.spawn_pickup(self, pos, player, kind, 0.06 * float(i), cb)


func spawn_zombie(kind: String, pos: Vector3, force_chase: bool = false) -> Zombie3D:
	var z := Zombie3D.new()
	z.force_chase = force_chase
	z.setup(kind, pos, player)
	add_child(z)
	z.global_position = Vector3(pos.x, 0.0, pos.z)
	z.died.connect(_on_zombie_died)
	return z


func _on_zombie_died(z: Zombie3D) -> void:
	kills += 1
	if player != null:
		player.add_prof("combat", 25)   # v0.83.5 三维：击杀涨战斗熟练度
	if hud != null:
		hud.set_kills(kills)
	_shake = maxf(_shake, 0.5)
	if _survival_loot_on:
		z.corpse_keep = true   # v0.86.2 正式/生存模式尸体都滞留 90s（空尸也不再 3.4s 消失）
		_fill_corpse_loot(z)
		if hud != null:
			var ztitle: String = z.corpse_kind_title() if z != null and is_instance_valid(z) else "丧尸"
			if z != null and is_instance_valid(z) and z.corpse_loot.size() > 0:
				hud.show_toast("击倒%s — 走近尸体按主键搜尸" % ztitle)
			else:
				hud.show_toast("击倒%s — 这具尸体身上没搜到东西" % ztitle)


func _update_occlusion() -> void:
	# 玩家走到树后面（树在屏幕上方、挡住角色）时，让树冠临时半透明
	for t in _trees:
		if t == null or not is_instance_valid(t):
			continue
		if t.dead:
			t.set_opacity(1.0)
			continue
		var dz: float = t.global_position.z - player.global_position.z
		var dx: float = absf(t.global_position.x - player.global_position.x)
		var occl: bool = dz < -0.6 and dz > -4.6 and dx < 2.3
		t.set_opacity(0.36 if occl else 1.0)


func _run_showcase(delta: float) -> void:
	# 主角展示：0-4.2s 脸部特写慢转 → 4.2-8.4s 全身环绕 + 挥砍 → 8.4s 起沿土路往西先走后跑（跟拍侧前方）
	# → 12.4s 缓步蹲下蹲走 → 16.3s 蹲定环绕收尾
	_showcase_t += delta
	var t := _showcase_t
	if t >= GATHER_T:
		_run_showcase_gather(t - GATHER_T, delta)
		return
	var bust := 1.0 - smoothstep(3.5, 4.2, t)
	var move_k := smoothstep(8.3, 8.9, t)
	var run_k := smoothstep(10.2, 10.5, t)
	var run_off := smoothstep(12.15, 12.4, t)
	var crouch_k := smoothstep(12.4, 12.95, t)
	var stop_k := smoothstep(16.0, 16.45, t)
	# 沿土路往西走（(-3,1)→(-11,2.2)→(-22,3.5) 这一段，空地+路面无遮挡）
	var dir_a := Vector3(-0.976, 0.0, 0.216).normalized()
	if move_k > 0.5:
		# 走/跑/蹲走/蹲定全程由演示接管（demo_control 一交回手动输入就会站起来）
		player.demo_control = true
		player.demo_move = dir_a if stop_k < 0.5 else Vector3.ZERO
		player.demo_crouch = crouch_k > 0.5
		player.demo_run = run_k > 0.5 and run_off < 0.5
	else:
		player.demo_control = false
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.demo_crouch = false
	# 镜头：站立展示阶段绕圈；移动阶段切到人物右前方侧拍并跟拍；蹲伏段压低拉近；收尾绕到正面看蹲姿
	var orbit_ang := PI - 0.75 + 0.38 * minf(t, 4.0) + 0.62 * clampf(t - 4.0, 0.0, 4.6)
	var yaw := player.yaw
	var move_ang := atan2(0.85 * cos(yaw) - 0.45 * sin(yaw), -0.85 * sin(yaw) - 0.45 * cos(yaw))
	var ang := lerp_angle(orbit_ang, move_ang, move_k)
	var end_k := smoothstep(16.3, 18.6, t)
	ang -= 0.28 * end_k   # 收尾保持 3/4 侧前方（正对脸看前倾会被透视压平，像站着）
	var dist := lerpf(lerpf(4.1, 0.80, bust), 3.4, move_k)
	dist = lerpf(dist, 3.1, crouch_k)
	dist = lerpf(dist, 2.7, end_k)
	var target_y := lerpf(lerpf(1.02, 1.70, bust), 0.95, move_k)
	target_y = lerpf(target_y, 0.62, crouch_k)
	target_y = lerpf(target_y, 0.58, end_k)
	var cam_y := lerpf(lerpf(1.15, 0.18, bust), 0.80, move_k)
	cam_y = lerpf(cam_y, 0.52, crouch_k)
	cam_y = lerpf(cam_y, 0.66, end_k)
	var target := player.global_position + Vector3(0.0, target_y, 0.0)
	cam.global_position = target + Vector3(sin(ang) * dist, cam_y, cos(ang) * dist)
	cam.look_at(target, Vector3.UP)
	if t > 4.3 and t < 8.1:
		_showcase_atk -= delta
		if _showcase_atk <= 0.0:
			_showcase_atk = 1.75
			player.try_attack()


# v0.19 怪物建模展示（--zomdemo）：0–4.5s 绕走尸近景 3/4 正面扫到侧面（中途挥抓一下）→ 4.5–9.0s 绕冲撞者仰拍式环绕
# v0.20 地图场景建模展示（--mapdemo）：镜头关键帧插值
# 0–4.2 破屋外景（东南侧绕到正面）→ 4.2–6.8 门口/屋内近景 → 6.8–9.6 右侧木栅栏 → 9.6–12.6 树与石头
func _run_mapdemo(delta: float) -> void:
	_mapdemo_t += delta
	var t := _mapdemo_t
	var keys := [
		[0.0, Vector3(-11.4, 1.25, -11.2), 0.55, 9.6, 4.4],
		[4.2, Vector3(-11.4, 1.25, -10.8), -0.45, 7.4, 3.2],
		[6.4, Vector3(-11.7, 1.15, -10.4), 0.30, 4.3, 1.7],
		[8.3, Vector3(-2.0, 1.2, -8.0), 0.62, 6.8, 5.6],
		[9.8, Vector3(10.5, 0.80, -7.5), 0.75, 5.6, 2.3],
		[11.6, Vector3(10.5, 0.80, -7.5), 0.35, 5.9, 2.5],
		[13.2, Vector3(-2.0, 1.2, -7.0), 0.20, 7.2, 5.2],
		[14.8, Vector3(3.8, 1.55, -6.4), 0.60, 6.6, 2.6],
		[17.8, Vector3(3.8, 1.55, -6.4), -0.50, 6.4, 2.5],
	]
	var i := 0
	while i < keys.size() - 2 and t > float(keys[i + 1][0]):
		i += 1
	var k0: Array = keys[i]
	var k1: Array = keys[i + 1]
	var u := clampf((t - float(k0[0])) / (float(k1[0]) - float(k0[0])), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u)
	var target: Vector3 = (k0[1] as Vector3).lerp(k1[1], u)
	var ang := lerpf(float(k0[2]), float(k1[2]), u)
	var dist := lerpf(float(k0[3]), float(k1[3]), u)
	var hh := lerpf(float(k0[4]), float(k1[4]), u)
	cam.global_position = target + Vector3(sin(ang) * dist, hh, cos(ang) * dist)
	cam.look_at(target, Vector3.UP)


# 怪物待机近景（--zomidle）：0–2.2 走尸头部正面 → 2.2–4.2 走尸全身斜侧 → 4.2–6.4 冲撞者头部 → 6.4–8.4 冲撞者斜侧
# 丧尸行走展示（--zomwalk）：0–6.5s 走尸绕圈行走（镜头跟拍前侧 3/4 → 侧后），6.5–13s 换成冲撞者
func _run_zomwalk(delta: float) -> void:
	_zwalk_t += delta
	var t := _zwalk_t
	# 0–4.5 走尸闲逛 → 4.5–9.5 走尸追人 → 9.5–13.5 冲撞者闲逛 → 13.5–19 冲撞者追人
	var brute_on := t >= 9.5
	var z: Zombie3D = _zom_b if brute_on else _zom_w
	if brute_on and not _zom_b.visible:
		_zom_b.visible = true
		_zom_w.visible = false
		_zom_b.model.run_ratio = 1.0
		_zom_b.model._z_phase = 0.0
		_zom_b.model._z_move = 0.0
		_zom_b.model._z_chase = 0.0
		_zom_b.model.chase_target = 0.0
		_zom_b.model._z_stutter_cd = 2.0
	var lt := t - (9.5 if brute_on else 0.0)
	var chase := lt >= (4.0 if brute_on else 4.5)
	z.model.run_ratio = 1.0
	z.model.chase_target = 1.0 if chase else 0.0
	# 走位放在空地中央（x 2.4~7.6, z -2.0~3.2），镜头绕行半径内没有树/石挡镜
	var center := Vector3(5.0, 0.0, 0.6)
	var radius := 2.6
	var spd := (0.218 if not chase else 0.519) if brute_on else (0.308 if not chase else 0.731)   # 线速度与游戏内一致（0.57/1.35、0.80/1.9 m/s ÷ 半径）
	var ang := -0.9 + lt * spd
	z.global_position = center + Vector3(sin(ang) * radius, 0.0, cos(ang) * radius)
	z.rotation.y = PI * 0.5 - ang
	z.yaw = z.rotation.y
	# 镜头：前侧 3/4（能看到正脸、前伸的双臂和拖步）慢慢绕到侧面
	var fwd := Vector3(cos(ang), 0.0, -sin(ang))
	var delta_a := lerpf(-0.85, 0.55, clampf(lt / 9.5, 0.0, 1.0))
	var off := Basis(Vector3.UP, delta_a) * fwd
	var tgt := z.global_position + Vector3(0.0, 1.12 if not brute_on else 1.55, 0.0)
	var dd := 3.5 if not brute_on else 4.6
	cam.global_position = tgt + off * dd + Vector3(0.0, 1.35 if not brute_on else 1.85, 0.0)
	cam.look_at(tgt, Vector3.UP)


func _run_zomidle(delta: float) -> void:
	_mapdemo_t += delta
	var t := _mapdemo_t
	var target: Vector3
	var ang: float
	var dist: float
	var hh: float
	if t < 2.2:
		target = _zom_w.global_position + Vector3(0.0, 1.62, 0.0)
		ang = lerpf(-0.45, 0.35, t / 2.2)
		dist = 1.55
		hh = 0.12
	elif t < 4.2:
		target = _zom_w.global_position + Vector3(0.0, 1.12, 0.0)
		ang = lerpf(0.9, 0.55, (t - 2.2) / 2.0)
		dist = 2.75
		hh = 0.35
	elif t < 6.4:
		target = _zom_b.global_position + Vector3(0.0, 2.02, -0.10)
		ang = lerpf(-0.45, 0.35, (t - 4.2) / 2.2)
		dist = 1.85
		hh = 0.14
	else:
		target = _zom_b.global_position + Vector3(0.0, 1.55, 0.0)
		ang = lerpf(0.9, 0.55, clampf((t - 6.4) / 2.0, 0.0, 1.0))
		dist = 3.6
		hh = 0.40
	cam.global_position = target + Vector3(sin(ang) * dist, hh, cos(ang) * dist)
	cam.look_at(target, Vector3.UP)


func _run_zomdemo(delta: float) -> void:
	_zomdemo_t += delta
	var t := _zomdemo_t
	var w_on := t < 5.6
	var target: Vector3
	var dist: float
	var cam_y: float
	var ang: float
	if w_on:
		target = _zom_w.global_position + Vector3(0.0, 1.02, 0.0)
		dist = 2.25
		cam_y = lerpf(0.30, 0.85, clampf((t - 1.2) / 4.4, 0.0, 1.0))
		ang = -0.60 + lerpf(0.0, 1.70, clampf(t / 5.6, 0.0, 1.0))
		var wt := [1.5, 2.5, 3.5, 4.5]   # v0.26 一次演示走尸 4 招（随机顺序由 randi 决定，演示里按顺序）
		if _zom_atk < wt.size() and t > wt[_zom_atk]:
			_zom_w.model.play_attack(0.62, "slash", _zom_atk)
			_zom_atk += 1
	else:
		target = _zom_b.global_position + Vector3(0.0, 1.45, 0.0)
		dist = 3.75
		cam_y = lerpf(0.35, 1.05, clampf((t - 5.6) / 3.5, 0.0, 1.0))
		ang = -0.60 + lerpf(0.0, 1.60, clampf((t - 5.6) / 4.5, 0.0, 1.0))
		var bt := [6.2, 7.2, 8.2]   # 冲撞者 3 招
		var bi := _zom_atk - 4
		if bi >= 0 and bi < bt.size() and t > bt[bi]:
			_zom_b.model.play_attack(0.62, "slash", bi)
			_zom_atk += 1
	cam.global_position = target + Vector3(sin(ang) * dist * cos(cam_y * 0.35), cam_y, cos(ang) * dist * cos(cam_y * 0.35))
	cam.look_at(target, Vector3.UP)


# v0.30 丧尸倒地/起身展示（--zomdown）：
# 0–1.2 站立待机 → 1.2 后倒仰躺（躺 2.7s，带抽搐）→ 3.9 翻身趴地→撑地→跪起→蹲起→站直（约 7.8s）
# → 9.3 前扑趴地 → 11.0 直接从趴地撑起站直（约 14.3s）
func _run_zomdown(delta: float) -> void:
	_zdown_t += delta
	var t := _zdown_t
	if _zdown_stage == 0 and t >= 1.2:
		_zdown_stage = 1
		_zom_w.model.play_down("supine", 0.72)
	elif _zdown_stage == 1 and t >= 3.9:
		_zdown_stage = 2
		_zom_w.model.play_getup(3.9)
	elif _zdown_stage == 2 and t >= 9.3:
		_zdown_stage = 3
		_zom_w.model.play_down("prone", 0.72)
	elif _zdown_stage == 3 and t >= 11.0:
		_zdown_stage = 4
		_zom_w.model.play_getup(3.3)
	# 镜头：从右前侧 3/4 看侧面动作，缓慢推近
	var u := clampf(t / 14.6, 0.0, 1.0)
	# 躺地/起身段把镜头推近压低看清动作，站立段拉远一点
	var lying := (t > 1.9 and t < 8.6) or (t > 9.9 and t < 14.8)
	var want := Vector3(lerpf(3.40, 2.95, u), 0.82 if lying else 1.10, lerpf(-0.95, -1.30, u) if lying else lerpf(-0.80, -1.15, u))
	if cam.global_position.length() < 0.01:
		cam.global_position = want
	cam.global_position = cam.global_position.lerp(want, clampf(delta * 3.5, 0.0, 1.0))
	var target := Vector3(0.0, lerpf(0.52, 0.78, smoothstep(0.0, 0.5, u)) if lying else 0.96, -2.0)
	cam.look_at(target, Vector3.UP)


func _run_faceshot(delta: float) -> void:
	# 调试用：正脸 3/4 近景慢扫（看脸部几何/布线）
	_face_t += delta
	hud.visible = false
	var ang := PI + lerpf(-0.85, 0.85, clampf(_face_t / 3.0, 0.0, 1.0))
	var target := player.global_position + Vector3(0.0, 1.70, 0.0)
	cam.global_position = target + Vector3(sin(ang) * 1.15, 0.03, cos(ang) * 1.15)
	cam.look_at(target, Vector3.UP)

func _run_hairshot(delta: float) -> void:
	# 调试用：头发三段镜头 —— 0-2.0s 俯视角看外轮廓参差 → 2.0-4.0s 侧后方看层次 → 4.0-6.0s 正脸 3/4 看刘海
	_hair_t += delta
	hud.visible = false
	var target := player.global_position + Vector3(0.0, 1.745, 0.0)
	var t := _hair_t
	if t < 2.0:
		var a := lerpf(-0.7, 0.7, clampf(t / 2.0, 0.0, 1.0))
		cam.global_position = target + Vector3(sin(a) * 0.14, 0.95, cos(a) * 0.14)
	elif t < 4.0:
		var k := clampf((t - 2.0) / 2.0, 0.0, 1.0)
		var ang := PI * 0.72 + lerpf(-0.55, 0.55, k)
		cam.global_position = target + Vector3(sin(ang) * 0.95, 0.20, cos(ang) * 0.95)
	else:
		var k := clampf((t - 4.0) / 2.0, 0.0, 1.0)
		var ang := PI + lerpf(-0.75, 0.75, k)
		cam.global_position = target + Vector3(sin(ang) * 1.02, 0.04, cos(ang) * 1.02)
	cam.look_at(target, Vector3.UP)


# 砍树 / 挖矿段（v0.12）：站到树前横砍 3 刀砍倒 → 站到石头前竖劈 3 下砸碎，镜头固定 3/4 右前方看刀路
# 俯视角移动演示（v0.14，--topmove）：不切展示镜头，用正式游戏镜头 + HUD 看动画状态
# 待机呼吸 → 起步/走 → 左右斜切 → 原地掉头（侧/后步混合）→ 跑 → 停步收脚 → 站定 → 再转向/跑/停
func _run_topmove(delta: float) -> void:
	_topmove_t += delta
	var t := _topmove_t
	var a0 := 1.7907   # 沿土路往西的朝向角（与展示段 dir_a 一致）
	var segs := [
		[0.0, 1.50, -1.0, false],
		[1.50, 3.30, a0, false],
		[3.30, 3.90, a0 + 0.8, false],
		[3.90, 4.50, a0 - 0.8, false],
		[4.50, 5.10, a0 + PI, false],
		[5.10, 6.90, a0 + PI, true],
		[6.90, 7.90, -1.0, false],
		[7.90, 8.80, -1.0, false],
		[8.80, 9.40, a0 + PI + 0.9, false],
		[9.40, 10.00, a0 + PI - 0.9, false],
		[10.00, 12.00, a0 + PI, true],
		[12.00, 13.20, -1.0, false],
	]
	var heading := -1.0
	var run_f := false
	for sg in segs:
		if t >= float(sg[0]) and t < float(sg[1]):
			heading = float(sg[2])
			run_f = bool(sg[3])
			break
	player.demo_control = true
	player.demo_crouch = false
	if heading < -0.5:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
	else:
		player.demo_move = Vector3(-sin(heading), 0.0, -cos(heading))
		player.demo_run = run_f


# 俯视角待机演示（v0.15，--topidle）：正式游戏镜头 + HUD，原地站 7.5s（> 一个 5.4s 重心微晃周期 + 2 个呼吸周期）
func _run_topidle(delta: float) -> void:
	_topidle_t += delta
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false


# 俯视角挥砍演示（v0.17，--topslash）：正式游戏镜头 + HUD
# 朝左前下方站定 0.8s → 每 0.70s 挥一刀共 6 刀（单手：竖劈/横扫/反斜劈 → 双手：大砍刀/长刀/大锤；间隔 0.70s < 1.6s 触发连击轮换）→ 收尾站 0.5s
func _spawn_corpse_at(cpos: Vector3, yaw: float, seed_v: int = 0) -> Node3D:
	var c: Node3D = CorpseScript.new()
	c.name = "Corpse"
	add_child(c)
	c.setup(cpos, yaw, seed_v)
	c.add_to_group("corpses")
	return c


func _spawn_feeder_on(corpse: Node3D, kind: String, offset_dir: Vector3, stand_dist: float = 0.54, ph_off: float = 0.0) -> Zombie3D:
	var cw: Vector3 = corpse.chest_world()
	var d := Vector3(offset_dir.x, 0.0, offset_dir.z).normalized()
	var root_p := Vector3(cw.x, 0.0, cw.z) + d * stand_dist
	root_p.y = 0.0
	var z := spawn_zombie(kind, root_p, false)
	var to_c := (Vector3(cw.x, 0.0, cw.z) - root_p).normalized()
	var fyaw := atan2(-to_c.x, -to_c.z)
	z.start_feeding(corpse, fyaw, root_p, ph_off)
	return z


func _build_ambient_corpses() -> void:
	# 正式游玩地图常驻：两组「尸体躺地 + 丧尸蹲地吃尸体」场景 + 两具已遇害躺地的尸体
	var ca := _spawn_corpse_at(Vector3(-5.2, 0.0, -1.6), 0.28, 0)
	_spawn_feeder_on(ca, "walker", Vector3(1.0, 0.0, 0.15), 0.54, 0.2)
	var cb := _spawn_corpse_at(Vector3(5.4, 0.0, -1.2), -0.35, 1)
	_spawn_feeder_on(cb, "walker", Vector3(-1.0, 0.0, -0.12), 0.54, 0.55)
	_spawn_feeder_on(cb, "walker", Vector3(1.0, 0.0, 0.10), 0.54, 2.15)
	_spawn_corpse_at(Vector3(0.0, 0.0, 6.0), 0.75, 2)
	_spawn_corpse_at(Vector3(-2.0, 0.0, -8.0), -0.5, 3)


# --zomlife：正式俯视角 + 手机 HUD 验收（v0.54 前半段《明日之后》举火把走跑+抡棒点燃；后半段连贯撕肉送嘴吃尸循环+惊动起身追人）
func _run_zomlife(delta: float) -> void:
	_zomlife_t += delta
	var t := _zomlife_t
	player.demo_control = true
	player.demo_run = false
	player.demo_move = Vector3.ZERO

	if _zomlife_stage == 0:
		_tb_clear_zombies()
		for cr in _crates:
			if is_instance_valid(cr):
				cr.queue_free()
		_crates.clear()
		_corpse_cleanup_for_zlife()
		for r in get_tree().get_nodes_in_group("resources"):
			if is_instance_valid(r):
				r.queue_free()
		_trees.clear()
		_zomlife_stage = 1
		_zomlife_min_flame = 99.0
		_zomlife_tor_swing = 0
		_zomlife_burn_hit = 0
		_zomlife_atk_seen.clear()
		player.switch_weapon("torch")
		player.global_position = Vector3(0.0, 0.0, 1.2)
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		_cam_pos = player.global_position + CAM_OFFSET
		for pp in [Vector3(-2.0, 0.0, -6.6), Vector3(1.9, 0.0, -7.2), Vector3(-0.2, 0.0, -8.0)]:
			var z := spawn_zombie("walker", pp, true)
			z.aggro_range = 22.0
			z.force_chase = true
			_zomlife_zs.append(z)

	elif _zomlife_stage == 1:
		# 0–1.5s 原地举着看火把 → 1.5–3.2s 走路举着 → 3.2–4.6s 跑步举着 → 4.8s 起连续抡棒砸丧尸并点燃
		if t < 1.5:
			player.demo_move = Vector3.ZERO
		elif t < 3.2:
			player.demo_move = Vector3(0.62, 0.0, -0.35)
		elif t < 4.6:
			player.demo_run = true
			player.demo_move = Vector3(-0.65, 0.0, -0.35)
		elif t < 12.4:
			# 小幅调整面向+每 0.88s 挥一次火把（0.80s 动作播完干净回到高举再下一棒）
			var slot_i := int(floor((t - 4.8) / 0.88))
			var local_t := fmod(t - 4.8, 0.88)
			if local_t < delta * 1.2 and slot_i > int(_zomlife_last_sw_idx):
				_zomlife_last_sw_idx = float(slot_i)
				# 若正面 2.5m 内没怪，往最近活尸方向挪半步；有怪直接 try_attack 自动面向
				var nz: Node3D = player._find_nearest_zombie(3.2) if player.has_method("_find_nearest_zombie") else null
				if nz == null:
					var any_z := _nearest_live_zombie()
					if any_z != null:
						player.demo_move = (any_z.global_position - player.global_position).normalized() * 0.7
				else:
					if player.gathering:
						player._end_gather(true)
					var nz2: Node3D = player._find_nearest_zombie(player.MELEE_LOCK_RANGE) if player.has_method("_find_nearest_zombie") else null
					if nz2 != null:
						player.face_pos(nz2.global_position)
						player.rotation.y = player.yaw
						player.facing = Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
						# 直接发起火把挥棒，跳过树/麻扫描分支（演示区资源已清空，仅做双保险）
						if player.attack_cd <= 0.0:
							player._start_swing("slash")
						else:
							player.try_attack()
		elif t >= 12.4:
			# 切回柴刀准备进入吃尸体观察段，同时验证火把收势/切换无残留
			if _zomlife_min_flame < 98.0 and player.model.weapon_kind == "torch":
				pass
			player.switch_weapon("machete")
			_zomlife_stage = 2
			for z0 in get_tree().get_nodes_in_group("zombies"):
				if is_instance_valid(z0):
					z0.queue_free()
			_tb_clear_zombies()
			_zomlife_zs.clear()
			player.hp = 100.0
			player.hp_changed.emit(player.hp, player.MAX_HP)
			player.global_position = Vector3(0.4, 0.0, 0.3)
			player.yaw = 0.0
			player.rotation.y = 0.0
			player.facing = Vector3(0.0, 0.0, -1.0)
			_cam_pos = player.global_position + CAM_OFFSET
			# 三只丧尸相位错开（不整齐划一同步播片），覆盖完整多轮循环
			var c1 := _spawn_corpse_at(Vector3(-1.3, 0.0, -4.0), 0.0, 0)
			var zc1 := _spawn_feeder_on(c1, "walker", Vector3(1.0, 0.0, 0.0), 0.54, 0.0)
			var c2 := _spawn_corpse_at(Vector3(1.8, 0.0, -4.05), 0.0, 1)
			var zc2 := _spawn_feeder_on(c2, "walker", Vector3(-1.0, 0.0, 0.0), 0.54, 0.95)
			var zc3 := _spawn_feeder_on(c2, "walker", Vector3(1.0, 0.0, 0.0), 0.54, 2.05)
			_zomlife_zs = [zc1, zc2, zc3]

	elif _zomlife_stage == 2:
		if t < 23.5:
			pass
		elif player.global_position.z > -0.85:
			player.demo_move = Vector3(0.0, 0.0, -1.0)
		if t >= 32.5 and not _zomlife_done:
			_zomlife_done = true
			print("ZOMLIFE_RESULT tor_swings=%d tor_min_flame_y=%.2f burn_ticks=%d fed_frames=%d rose=%d/%d hp=%.1f" % [_zomlife_tor_swing, _zomlife_min_flame, _zomlife_burn_hit, _zomlife_fed_frames, _zomlife_rose_cnt, 3, player.hp])

	if player.hp < 65.0:
		player.hp = 94.0
		player.hp_changed.emit(player.hp, player.MAX_HP)

	# 火把段监测：统计挥棒次数、火焰最低点高度、灼烧覆盖数
	if _zomlife_stage == 1 and player.model != null and player.model._torch_flame_node != null and player.model.weapon_kind == "torch" and not player.model.is_switching():
		if player.model.attack_t > 0.0 and player.model.attack_mode == "slash":
			if not _zomlife_atk_seen.get("tor_swing", false):
				_zomlife_atk_seen["tor_swing"] = true
				_zomlife_tor_swing += 1
		elif player.model.attack_t <= 0.0:
			_zomlife_atk_seen["tor_swing"] = false
		var fpos: Vector3 = player.model.global_transform.affine_inverse() * (player.model._torch_flame_node.global_transform * Vector3(0.0, -0.14, 0.0))
		_zomlife_min_flame = minf(_zomlife_min_flame, fpos.y)
	var burning_n := 0
	for z in get_tree().get_nodes_in_group("zombies"):
		if not is_instance_valid(z) or z.dead or z.model == null:
			continue
		if z.burn_t > 0.0:
			burning_n += 1
		if z.state == "feed" and z.model._z_feed_w > 0.9:
			_zomlife_fed_frames += 1
	# 火把段保持场上至少 2 只怪可打（死掉的补一只，演示中段不空场）
	if _zomlife_stage == 1 and t > 6.5 and int(t * 2.0) != int((t - delta) * 2.0):
		var live_c := 0
		for z in get_tree().get_nodes_in_group("zombies"):
			if is_instance_valid(z) and not z.dead:
				live_c += 1
		if live_c < 2:
			var ang2 := t * 1.7
			var zp := player.global_position + Vector3(cos(ang2) * 4.2, 0.0, sin(ang2) * 4.2 - 2.2)
			var zn := spawn_zombie("walker", Vector3(zp.x, 0.0, zp.z), true)
			if zn != null:
				zn.aggro_range = 22.0
				zn.force_chase = true
	# 监控血量灼烧受伤叠加上限，别怪在演示里堆太多压死角色（hp 已在上面兜底）
	_zomlife_burn_hit = maxi(_zomlife_burn_hit, burning_n)
	_zomlife_rose_cnt = 0
	for z in _zomlife_zs:
		if is_instance_valid(z) and z.state != "feed":
			_zomlife_rose_cnt += 1


func _nearest_live_zombie() -> Node3D:
	var best: Node3D = null
	var bd := 1e9
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z) and not z.dead:
			var d := player.global_position.distance_to(z.global_position)
			if d < bd:
				bd = d
				best = z
	return best


func _corpse_cleanup_for_zlife() -> void:
	for c in get_tree().get_nodes_in_group("corpses"):
		if is_instance_valid(c):
			c.queue_free()


func _run_topslash(delta: float) -> void:
	_topslash_t += delta
	player.demo_control = true
	player.demo_crouch = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	# 面向屏幕左前下方（3/4 正面朝镜头，右臂拉弓/劈出的轮廓最清楚）
	player.face_pos(player.global_position + Vector3(-0.62, 0.0, 0.78))
	var t := _topslash_t
	if _topslash_swung < 6 and t >= 0.8 + _topslash_swung * (player.ATTACK_DUR + 0.06):
		player.try_attack()
		_topslash_swung += 1


# 俯视角踢击演示（v0.18，--topkick）：正式镜头 + HUD
# 站 0.5s → 朝丧尸起跑 → 贴近到 1.85m 按 K 踢击（跑上去蹬在它身上）→ 后空翻往后退两步 → 站定看丧尸趔趄退两步
# 俯视角丧尸行走/追人演示（v0.23，--topwalk）：正式游戏镜头 + HUD，玩家站着不动
# 0–4.5s 走尸闲逛（拖步）→ 4.5–11s 发现玩家开始追（冲向镜头）→ 11s 换冲撞者：11–15.5s 闲逛 → 15.5–23s 追人
func _run_topwalk(delta: float) -> void:
	_topwalk_t += delta
	var t := _topwalk_t
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	if _topwalk_stage == 0 and t >= 4.5:
		_topwalk_stage = 1
		if _tw_z != null:
			_tw_z.aggro_range = 12.0
			_tw_z.state = "chase"
	elif _topwalk_stage == 1 and t >= 11.0:
		_topwalk_stage = 2
		if _tw_z != null:
			_tw_z.queue_free()
			_tw_z = null
		_tw_z = spawn_zombie("brute", Vector3(0.6, 0.0, -4.6), false)
		_tw_z.aggro_range = 0.0
		_tw_z.home = Vector3(0.6, 0.0, -4.6)
	elif _topwalk_stage == 2 and t >= 15.5:
		_topwalk_stage = 3
		if _tw_z != null:
			_tw_z.aggro_range = 14.0
			_tw_z.state = "chase"


# v0.31 俯视角正式游戏镜头 + HUD（--topdown）：看丧尸倒地爬起/趴地爬起在实战镜头里的样子
# 0–1.0 站立 → 1.0 后倒仰躺（躺 2.6s）→ 3.6 翻身趴地撑起站直（约 7.5s）→ 8.5 前扑趴地 → 10.3 直接撑起站直（约 13.6s）
func _run_topdown(delta: float) -> void:
	_topdown_t += delta
	var t := _topdown_t
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	var z := _tw_z
	if z == null or not is_instance_valid(z):
		return
	if _topdown_stage == 0 and t >= 1.0:
		_topdown_stage = 1
		z.model.play_down("supine", 0.72)
	elif _topdown_stage == 1 and t >= 3.6:
		_topdown_stage = 2
		z.model.play_getup(3.9)
	elif _topdown_stage == 2 and t >= 8.5:
		_topdown_stage = 3
		z.model.play_down("prone", 0.72)
	elif _topdown_stage == 3 and t >= 10.3:
		_topdown_stage = 4
		z.model.play_getup(3.3)


func _run_topkick(delta: float) -> void:
	_topkick_t += delta
	player.demo_control = true
	player.demo_crouch = false
	var z := _topkick_z
	if z == null or not is_instance_valid(z):
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		return
	var to: Vector3 = z.global_position - player.global_position
	to.y = 0.0
	var d := to.length()
	if _topkick_started:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		return
	if _topkick_t < 0.5:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
	elif d > 1.85:
		player.demo_move = to.normalized()
		player.demo_run = true
	else:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		if player.try_kick():
			_topkick_started = true


# 俯视角蹲伏演示（v0.17，--topcrouch）：正式游戏镜头 + HUD
# 站 1.2s → 下蹲（0.2s 沉下去）+ 蹲姿待机 2.2s → 蹲走直行 2.6s → 蹲着斜切左 0.7s → 斜切右 0.7s → 直行 0.8s → 停步起身 1.4s
func _run_topcrouch(delta: float) -> void:
	_topcrouch_t += delta
	var t := _topcrouch_t
	var a0 := 1.7907   # 同 --topmove：沿土路往西
	var segs := [
		[0.0, 1.20, -1.0, false],
		[1.20, 3.60, -1.0, true],
		[3.60, 6.20, a0, true],
		[6.20, 6.90, a0 + 0.8, true],
		[6.90, 7.60, a0 - 0.8, true],
		[7.60, 8.40, a0, true],
		[8.40, 9.80, -1.0, false],
	]
	var heading := -1.0
	var crouch_f := false
	for sg in segs:
		if t >= float(sg[0]) and t < float(sg[1]):
			heading = float(sg[2])
			crouch_f = bool(sg[3])
			break
	player.demo_control = true
	player.demo_crouch = crouch_f
	if heading < -0.5:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
	else:
		player.demo_move = Vector3(-sin(heading), 0.0, -cos(heading))
		player.demo_run = false


# 俯视角采集演示（v0.15，--topgather）：正式镜头 + HUD，完整走一遍采集框架
# 靠近树（显示提示）→ 进入采集（双手横砍 ×3，0.8s 一刀）→ 倒树/碎裂/掉落拾取 → 走到石头（提示）→ 挖 2 下 → 走开打断（进度保留 50%）
# → 回采到崩裂（4 下，0.6s 一下）→ 掉落拾取
func _run_topgather(delta: float) -> void:
	_topg_t += delta
	player.demo_control = true
	player.demo_crouch = false
	match _topg_stage:
		0:
			player.demo_move = Vector3.ZERO
			player.demo_run = false
			if _topg_t >= 0.8:
				_topg_next(1)
		1:
			if _topg_walk_to(tree_demo.global_position, 1.25, true):
				_topg_next(2)
				player.try_attack()
		2:
			player.demo_move = Vector3.ZERO
			player.demo_run = false
			if _topg_t >= 4.9:
				_topg_next(3)
		3:
			if _topg_walk_to(rock_demo.global_position, 1.55, true):
				_topg_next(4)
				player.try_attack()
		4:
			if _topg_t >= 1.42:
				# 主动走开 → 打断采集（进度保留 50%）
				var away: Vector3 = player.global_position - rock_demo.global_position
				away.y = 0.0
				player.demo_move = away.normalized()
				player.demo_run = false
				if _topg_t >= 2.10:
					_topg_next(5)
			else:
				player.demo_move = Vector3.ZERO
				player.demo_run = false
		5:
			player.demo_move = Vector3.ZERO
			player.demo_run = false
			if _topg_t >= 0.9:
				_topg_next(6)
		6:
			if _topg_walk_to(rock_demo.global_position, 1.55, true):
				_topg_next(7)
				player.try_attack()
		7:
			player.demo_move = Vector3.ZERO
			player.demo_run = false
		_:
			player.demo_move = Vector3.ZERO
			player.demo_run = false


func _topg_next(stage: int) -> void:
	_topg_stage = stage
	_topg_t = 0.0


func _topg_walk_to(target: Vector3, stop_dist: float, run_f: bool) -> bool:
	var to := target - player.global_position
	to.y = 0.0
	if to.length() <= stop_dist:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		return true
	player.demo_move = to.normalized()
	player.demo_run = run_f
	return false


func _gather_place(target_pos: Vector3, stand_dist: float) -> void:
	player.global_position = Vector3(target_pos.x, 0.0, target_pos.z + stand_dist)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.crouched = false
	player.crouch_ratio = 0.0
	player.model.crouch_ratio = 0.0
	player.model.run_ratio = 0.0
	player.reset_motion()


func _run_showcase_gather(gt: float, delta: float) -> void:
	_gather_t += delta
	if _gather_stage == 0:
		_gather_stage = 1
		_gather_t = 0.0
		_gather_started = false
		_gather_place(tree_demo.global_position, 1.15)
	elif _gather_stage == 1:
		if not _gather_started and _gather_t >= 0.25:
			_gather_started = true
			player.look_at_pos(tree_demo.global_position)
			player.try_attack()
		# 砍树 3 下（0.8s 一次）→ 倒树 0.55s → 0.5s 后碎裂掉木材 → 扫完掉落再切到石头
		if is_instance_valid(tree_demo) and tree_demo.dead and _gather_t >= 4.8:
			_gather_stage = 2
			_gather_t = 0.0
			_gather_started = false
			_gather_place(rock_demo.global_position, 1.55)
	elif _gather_stage == 2:
		if not _gather_started and _gather_t >= 0.25:
			_gather_started = true
			player.look_at_pos(rock_demo.global_position)
			player.try_attack()
	is_tree_ok = _gather_stage <= 1
	# 镜头：人物右前侧 3/4 侧拍（侧着看刀路最清楚），目标方向略偏到画面左边
	var yaw := player.yaw
	var ang := atan2(0.90 * cos(yaw) - 0.42 * sin(yaw), -0.90 * sin(yaw) - 0.42 * cos(yaw))
	var is_tree := is_tree_ok
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var target := player.global_position + fwd * (0.46 if is_tree else 0.64) + Vector3(0.0, 0.95 if is_tree else 0.84, 0.0)
	var dist := 3.15 if is_tree else 3.40
	var cam_y := 0.80 if is_tree else 1.00
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 4.0)
		target.y += sin(_time * 53.0) * 0.05 * _shake
		cam_y += sin(_time * 61.0 + 0.7) * 0.04 * _shake
	cam.global_position = target + Vector3(sin(ang) * dist, cam_y, cos(ang) * dist)
	cam.look_at(target, Vector3.UP)
	# 展示段不让树变半透明（侧拍时树挡不住人，留着实心看得清）
	if is_instance_valid(tree_demo) and not tree_demo.dead:
		tree_demo.set_opacity(1.0)
# 近景持枪姿势演示（--gunpose）：步枪低戒备→抵肩瞄准→点射，手枪低戒备→双手据枪→点射，最后演示走/跑持枪携行
func _run_gunpose(delta: float) -> void:
	_gunpose_t += delta
	var t := _gunpose_t
	player.demo_control = true
	player.demo_crouch = false
	player.demo_run = false
	player.demo_move = Vector3.ZERO
	var m: Humanoid = player.model
	if t >= 3.2 and t < 6.4:
		m.set_gun_aim(true)
	if t >= 6.4 and _gun_step < 1:
		_gun_step = 1
	if t >= 6.4 and t < 9.0:
		# 步枪点射两串
		for st in [6.55, 6.70, 6.85, 7.65, 7.80, 7.95, 8.40]:
			if absf(t - st) < delta * 0.6:
				m.fire_gun()
	if t >= 9.0 and _gun_step < 2:
		_gun_step = 2
		m.set_gun_aim(false)
		m.equip_weapon("pistol")
	if t >= 10.0 and _gun_step < 3:
		_gun_step = 3
		m.set_gun_aim(true)
	if t >= 12.0 and t < 14.2:
		for st in [12.10, 12.32, 12.54, 13.20, 13.42]:
			if absf(t - st) < delta * 0.6:
				m.fire_gun()
	if t >= 14.2 and _gun_step < 4:
		_gun_step = 4
		m.set_gun_aim(false)
		m.equip_weapon("rifle")
	if t < 14.8:
		player.look_at_pos(player.global_position + Vector3(0.45, 0.0, -5.0))
	if t >= 14.8 and t < 17.2:
		# 步枪沿路直线奔跑携行（朝世界 -Z 跑）
		player.demo_move = Vector3(0.0, 0.0, -1.0)
		player.demo_run = true
	elif t >= 17.2 and t < 17.9:
		# 停步端枪站稳
		player.look_at_pos(player.global_position + Vector3(-0.3, 0.0, -5.0))
	if t >= 17.9 and _gun_step < 5:
		_gun_step = 5
		m.equip_weapon("pistol")
	if t >= 18.6 and t < 20.8:
		# 手枪沿路折返奔跑携行（朝世界 +Z 跑回起点方向）
		player.demo_move = Vector3(0.0, 0.0, 1.0)
		player.demo_run = true
	elif t >= 20.8:
		player.look_at_pos(player.global_position + Vector3(0.4, 0.0, -5.0))

	# 镜头：不同段换机位看清握持与抵肩细节
	var basis_p := Basis(Vector3.UP, player.rotation.y)
	var target := player.global_position + Vector3(0.0, 1.26, 0.0)
	var off := Vector3(1.55, 0.45, -1.85)
	if t < 3.2:
		# 右前 3/4 看低位持枪
		off = Vector3(1.55, 0.45, -1.85)
	elif t < 6.4:
		# 先看左前 3/4 看左手托护木，再绕到右侧看抵肩与瞄具高度
		var u := smoothstep(3.2, 5.0, t)
		off = Vector3(lerpf(-1.75, 2.10, u), 0.40, lerpf(-1.65, -0.35, u))
	elif t < 9.0:
		# 左前 3/4 看枪口火光与后坐
		var u2 := smoothstep(6.4, 7.0, t)
		off = Vector3(lerpf(2.35, -2.05, u2), 0.48, lerpf(-0.55, -1.55, u2))
	elif t < 14.2:
		# 手枪近景正侧 3/4，稍后拉近看双手包握
		var u3 := smoothstep(9.0, 10.5, t)
		var dist_scale := lerpf(1.0, 0.84, u3)
		var u4 := smoothstep(11.6, 12.6, t)
		off = Vector3(lerpf(-1.75, 0.85, u4), 0.38, -2.15) * dist_scale
	elif t < 20.8:
		# 跑步携行：固定世界前侧 3/4 机位（看枪口朝向、双手托枪和前臂摆动；停步时硬切到另一侧前方）
		target = player.global_position + Vector3(0.0, 1.15, 0.0)
		var roff := Vector3(1.95, 0.35, -2.35) if t < 17.6 else Vector3(-1.95, 0.38, 2.35)
		cam.global_position = target + roff
		cam.look_at(target, Vector3.UP)
		return
	else:
		# 停步收枪回正
		target = player.global_position + Vector3(0.0, 1.18, 0.0)
		off = Vector3(1.85, 0.42, -1.95)
	var want_cam := player.global_position + basis_p * off
	cam.global_position = cam.global_position.lerp(want_cam, clampf(delta * 5.0, 0.0, 1.0)) if cam.global_position.length() > 0.01 else want_cam
	cam.look_at(target, Vector3.UP)

# 俯视角正式游戏镜头 + HUD 持枪演示（--topgun）
func _top_spawn_wave(center: Vector3, offsets: Array) -> void:
	# 只追加新靶子、不清除旧尸体（避免释放实例导致外部引用报错），全部放在世界 -Z 前方镜头可见带内
	for off_v in offsets:
		var off: Vector3 = off_v
		var tz := spawn_zombie("walker", center + off, false)
		if tz != null:
			tz.player = null
			tz.aggro_range = 0.0
			_gun_targets.append(tz)

func _run_topgun(delta: float) -> void:
	_topgun_t += delta
	var t := _topgun_t
	player.demo_control = true
	player.demo_crouch = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	var m: Humanoid = player.model
	# 最近活着的目标点
	var aim_pt := player.global_position + Vector3(0.0, 0.0, -5.0)
	var best_d := 999.0
	for tz in _gun_targets:
		if is_instance_valid(tz) and not tz.dead:
			var dd: float = tz.global_position.distance_squared_to(player.global_position)
			if dd < best_d:
				best_d = dd
				aim_pt = tz.global_position

	if t < 1.6:
		# 低戒备站姿端枪
		player.look_at_pos(aim_pt)
	elif t < 4.6:
		# 步枪举枪瞄准 + 点射
		m.set_gun_aim(true)
		player.look_at_pos(aim_pt)
		for st in [2.3, 2.48, 3.35, 3.50, 3.65, 4.05]:
			if absf(t - st) < delta * 0.6:
				m.fire_gun()
	elif t < 7.0:
		# 步枪低戒备向左横走一小段再停（不出画面）
		m.set_gun_aim(false)
		if t >= 4.8 and t < 5.65:
			player.demo_move = Vector3(-1.0, 0.0, -0.15).normalized() * 0.85
		else:
			player.look_at_pos(aim_pt)
	elif t < 9.4:
		# 步枪跑步携行（向右前方跑回中路，双手握稳、前倾微拧身、枪带惯性滞后）再停步面向前方
		if t < 8.8:
			player.demo_move = Vector3(1.0, 0.0, -0.2).normalized()
			player.demo_run = true
		else:
			player.look_at_pos(player.global_position + Vector3(0.0, 0.0, -10.0))
	elif t < 13.0:
		# 换手枪：前方补一波靶子，低戒备→双手据枪瞄准→射击
		if _gun_step < 20:
			_gun_step = 20
			m.set_gun_aim(false)
			m.equip_weapon("pistol")
			_top_spawn_wave(player.global_position, [Vector3(-1.4, 0.0, -4.5), Vector3(1.2, 0.0, -5.0), Vector3(-0.2, 0.0, -5.8)])
		if t >= 10.2:
			m.set_gun_aim(true)
		player.look_at_pos(aim_pt)
		for st in [11.0, 11.24, 11.48, 12.15, 12.39]:
			if absf(t - st) < delta * 0.6:
				m.fire_gun()
	else:
		# 换步枪蹲姿据枪点射（前方再补两个靶子保证有活靶）
		if _gun_step < 22:
			_gun_step = 22
			m.equip_weapon("rifle")
			m.set_gun_aim(true)
			_top_spawn_wave(player.global_position, [Vector3(1.3, 0.0, -4.5), Vector3(-1.1, 0.0, -5.0)])
		player.demo_crouch = true
		player.look_at_pos(aim_pt)
		for st in [14.05, 14.20, 14.35, 14.85, 15.0]:
			if absf(t - st) < delta * 0.6:
				m.fire_gun()

func _on_hud_action(action: String) -> void:
	if player == null:
		return
	# v0.89 世界地图：划区建区域 / 进入区域 / 删除区域
	if action == "world_create":
		_world_create_from_panel()
		return
	if action.begins_with("world_enter:"):
		_enter_region(int(action.substr(12)))
		return
	if action.begins_with("world_delete:"):
		_world_delete_region(int(action.substr(13)))
		return
	# v0.86 拾取窗口：逐件拿取 / 全部拾取 / 关闭
	if action == "loot_close":
		_close_loot_window()
		return
	if action == "loot_take_all":
		_loot_take_all()
		return
	if action.begins_with("loot_take:"):
		_loot_take(int(action.substr(10)))
		return
	if action.begins_with("slot_"):
		var sk := action.substr(5)
		if not hud.build_open:
			player.switch_weapon(sk)
		return
	# v0.67 主/副武器两格 +「换」+ 背包主副武器页
	if action.begins_with("equip_slot:"):
		if not hud.build_open and not hud.bag_open:
			player.equip_slot(int(action.substr(11)))
		return
	if action == "swap_slots":
		if not hud.build_open:
			player.swap_weapon_slots()
		return
	if action.begins_with("set_slot:"):
		var ps := action.substr(9).split(":")
		if ps.size() == 2:
			player.assign_slot(int(ps[0]), String(ps[1]))
		return
	if action == "toggle_build":
		if hud.bag_open:
			hud.close_bag()
		if build_sys != null:
			build_sys.toggle_build()
		hud.flash_button("toggle_build", 0.32)
		return
	if action == "door_toggle":
		if build_sys != null:
			build_sys.toggle_door_near(player.global_position)
		return
	if action == "light_fire":
		_light_campfire_near()
		return
	if action.begins_with("build_mode:"):
		if build_sys != null:
			build_sys.set_mode(action.substr(11))
		return
	if action.begins_with("build_piece:"):
		if build_sys != null:
			build_sys.select_piece(action.substr(12))
		return
	if action == "build_rotate":
		if build_sys != null:
			build_sys.rotate_piece()
		return
	if action == "build_confirm":
		if build_sys != null:
			build_sys.confirm_current()
		return
	if action == "build_ground":
		if build_sys != null and hud != null:
			var wp: Vector3 = build_sys.screen_to_ground(hud.ground_tap)
			if wp != Vector3.INF:
				build_sys.set_preview_at(wp)
				build_sys.manual_timer = 1.2
				build_sys.confirm_current()
		return
	# v0.78 工作台制作（明日之后口径：选配方 → 定份数 → 排单当场扣料 → 队列走时间 → 出货）
	if action == "st_open_near":
		if _near_station != null:
			_on_hud_action("open_station:" + String(_near_station.kind))
		return
	if action.begins_with("open_station:"):
		var st_k := action.substr(13)
		if _stations_by_kind.has(st_k) and hud != null:
			if build_sys != null and build_sys.active:
				build_sys.close_build()
			hud.open_station(st_k)
		return
	if action.begins_with("st_craft:"):
		var st_sp := action.split(":")
		if st_sp.size() >= 4:
			_station_craft(String(st_sp[1]), int(st_sp[2]), int(st_sp[3]))
		return
	if action.begins_with("st_cancel:"):
		var st_sp2 := action.split(":")
		if st_sp2.size() >= 3:
			_station_cancel(String(st_sp2[1]), int(st_sp2[2]))
		return
	if action.begins_with("st_upgrade:"):
		_station_upgrade(action.substr(11))
		return
	if action.begins_with("craft:"):
		var rid := action.substr(6)
		if player.craft_recipe(rid):
			_play_surv_sfx("craft_done", -4.0)
			var ctxt := _craft_reward_text(rid)
			hud.show_toast("制作完成：" + ctxt)
			FX3D.spawn_number(self, player.global_position + Vector3(0.0, 2.25, 0.0), ctxt, Color(0.48, 1.0, 0.58), hud.font, 52)
			_sv_stats["crafts"] = int(_sv_stats["crafts"]) + 1
		return
	# v0.73 穿戴装备（粗麻背心 / 粗麻短裤）：制作并穿上 / 穿上↔脱下
	if action.begins_with("gear_craft:"):
		var gid := action.substr(11)
		print("[GEAR] gear_craft:%s cloth=%d -> %s" % [gid, int(player.inv.get("cloth", 0)), str(player.gear_can_craft(gid))])
		if player.gear_craft(gid):
			_play_surv_sfx("craft_done", -4.0)
			var gtxt := player.last_craft_text
			hud.show_toast("制作完成：" + gtxt)
			FX3D.spawn_number(self, player.global_position + Vector3(0.0, 2.25, 0.0), gtxt, Color(0.94, 0.82, 0.50), hud.font, 46)
			_sv_stats["crafts"] = int(_sv_stats["crafts"]) + 1
		return
	if action.begins_with("gear_toggle:"):
		var gid2 := action.substr(12)
		print("[GEAR] gear_toggle:%s owned=%s worn_before=%s cloth=%d" % [gid2, str(bool(player.gear_owned.get(gid2, false))), str(player.is_gear_on(gid2)), int(player.inv.get("cloth", 0))])
		if bool(player.gear_owned.get(gid2, false)):
			player.toggle_gear(gid2)
			_play_surv_sfx("craft_done", -8.0)
			hud.show_toast(player.last_gear_text)
		return
	# v0.82 背包：整理 / 丢弃整格（丢弃由 HUD 二次确认后触发）
	if action == "bag_sort":
		player.bag_sort()
		hud.show_toast("背包已整理（耗材 → 材料 → 装备，同类按品质排序）")
		return
	if action.begins_with("bag_discard:"):
		var did := action.substr(12)
		var dnm := String(Player3D.BAG_ITEM_DEFS.get(did, {}).get("name", did))
		if player.bag_discard(did):
			if hud.bag_sel == did:
				hud.bag_sel = ""
			_play_surv_sfx("pickup", -8.0)
			hud.show_toast("已丢弃「%s」整格" % dnm)
		return
	match action:
		"bandage", "use_bandage":
			if player.start_heal("bandage"):
				hud.flash_button("bandage", 0.3)
		"use_food":
			player.start_heal("food")
		"backpack":
			hud.toggle_bag()
		"slot_machete":
			player.switch_weapon("machete")
		"slot_rifle":
			player.switch_weapon("rifle")
		"slot_pistol":
			player.switch_weapon("pistol")
		"slot_shotgun":
			player.switch_weapon("shotgun")
		"reload":
			player.request_reload()
		"aim":
			player.toggle_aim()
		"crouch":
			player.toggle_crouch()

# 手机触屏 UI：换弹与切换武器演示（--mobgun 正式俯视角 + HUD；--mobgunclose 近景看弹匣与拉栓细节）
func _run_mobgun(delta: float) -> void:
	_mobgun_t += delta
	var t := _mobgun_t
	var m: Humanoid = player.model
	var mv := Vector2.ZERO
	var fire := false
	if t < 1.4:
		# 柴刀 + 左下摇杆轻推走位
		if t >= 0.35 and t < 1.2:
			mv = Vector2(0.38, -0.22)
	elif t < 1.5:
		pass
	# 各节点按钮点击（全部走真实 _on_hud_action 回调 + 按钮光圈高亮）
	_mob_once(0, t >= 1.5, "slot_rifle")
	_mob_once(1, t >= 5.0, "reload")
	_mob_once(2, t >= 7.6, "slot_pistol")
	_mob_once(3, t >= 9.6, "reload")
	_mob_once(4, t >= 11.4, "slot_rifle")
	_mob_once(5, t >= 11.9, "aim")
	_mob_once(6, t >= 13.9, "aim")
	_mob_once(7, t >= 14.6, "reload")
	_mob_once(8, t >= 15.5, "slot_pistol")
	_mob_once(9, t >= 16.25, "hud_toast_cancel")
	_mob_once(10, t >= 16.3, "slot_rifle")
	_mob_once(11, t >= 18.0, "slot_machete")
	_mob_once(12, t >= 18.5, "spawn_melee")

	if t >= 2.0 and t < 2.5:
		mv = Vector2(0.30, -0.10)
	elif t >= 2.7 and t < 4.7:
		fire = true
	elif t >= 5.0 and t < 7.1:
		# 步枪换弹中途推摇杆慢走一小段，演示移动中换弹
		if t >= 5.75 and t < 6.65:
			mv = Vector2(0.26, -0.08)
	elif t >= 8.3 and t < 9.5:
		fire = true
	elif t >= 12.4 and t < 13.8:
		fire = true
	elif t >= 16.7 and t < 17.7:
		fire = true   # 切回步枪后立刻能打，证明状态正常
	elif t >= 18.55 and t < 19.5:
		# 摇杆推向近身靶子（_mob_once 12 刷在正前 2.1m）
		mv = Vector2(-0.18, -0.85)
	elif t >= 19.6 and t < 21.7:
		fire = true   # 柴刀主按钮：连续挥砍

	hud.set_virtual_input(mv, fire)

	if mobgun_close:
		# 近景机位：默认斜前上方，换弹/切枪时略推近看弹匣井、枪机与套筒
		var basis_p := Basis(Vector3.UP, player.yaw)
		var target := player.global_position + basis_p * Vector3(-0.03, 1.18, -0.12)
		var off := Vector3(-1.62, 0.72, -1.56)
		if m.is_reloading():
			target = player.global_position + basis_p * Vector3(-0.03, 1.22, -0.14)
			off = Vector3(-1.20, 0.64, -1.24)
		elif m.is_switching():
			target = player.global_position + basis_p * Vector3(0.0, 1.12, -0.10)
			off = Vector3(-1.55, 0.62, -1.50)
		var want := player.global_position + basis_p * off
		cam.global_position = cam.global_position.lerp(want, clampf(delta * 6.5, 0.0, 1.0))
		cam.look_at(target, Vector3.UP)

func _sg_spawn_pack(offsets: Array) -> void:
	for off_v in offsets:
		var off: Vector3 = off_v
		var tz := spawn_zombie("walker", player.global_position + off, false)
		if tz != null:
			tz.player = null
			tz.aggro_range = 0.0
			_gun_targets.append(tz)

# 土制猎枪「单发拉栓」演示：
# 第 1 段（点按开火）：切猎枪 → 3 次独立点射（每次打完左手自动离护木抓枪机柄、后拉退壳抛弹壳、前推上膛再回护木）
# 第 2 段（按住开火不放）：证明按住也不会连发扫射，而是严格「打一枪 → 拉栓 0.66s → 打下一枪」，6 发打空后自动装填
# 第 3 段：满/半弹仓手动点换弹（无弹匣、往装填口按弹）→ 举枪瞄准单发拉栓
# 第 4 段：切步枪再切回猎枪验证四格切枪栏 → 再来两轮点射收尾
func _run_sgdemo(delta: float) -> void:
	_sg_t += delta
	var t := _sg_t
	var fire := false
	var mv := Vector2.ZERO
	_mob_once(0, t >= 0.45, "slot_shotgun")

	# 独立点按：短促触发 0.10s（只在非拉栓窗口按下）
	for tap_t in [1.40, 2.65, 3.90, 9.40, 13.90, 17.80, 19.05]:
		if t >= float(tap_t) and t < float(tap_t) + 0.10:
			fire = true

	# 按住开火不放（检验单发拉栓门控 + 空仓自动装填）
	if t >= 4.85 and t < 8.70:
		fire = true

	# 手动换弹（HUD 换弹键）
	_mob_once(1, t >= 10.75, "reload")
	# 瞄准开一发再收枪
	_mob_once(2, t >= 13.25, "aim")
	_mob_once(3, t >= 14.95, "aim")
	# 四格切枪栏切走再切回 + 补一波靶子
	_mob_once(4, t >= 15.40, "slot_rifle")
	_mob_once(5, t >= 15.55, "spawn_sg_pack")
	_mob_once(6, t >= 16.75, "slot_shotgun")

	hud.set_virtual_input(mv, fire)
	if sgdemo_close:
		var basis_p := Basis(Vector3.UP, player.yaw)
		var target: Vector3 = player.global_position + basis_p * Vector3(0.02, 1.25, -0.16)
		# 相对枪身目标的前左上方机位（约 31°–37° 俯角直接看机匣顶与左手抓柄）
		var rel_off := Vector3(-0.80, 0.74, -0.90)
		if m_bolting_now():
			target = player.global_position + basis_p * Vector3(0.04, 1.25, -0.21)
			rel_off = Vector3(-0.78, 0.80, -0.90)
		var want := target + basis_p * rel_off
		cam.global_position = cam.global_position.lerp(want, clampf(delta * 7.5, 0.0, 1.0))
		cam.look_at(target, Vector3.UP)

func m_bolting_now() -> bool:
	return player != null and player.model != null and player.model.is_cycling_bolt()

func _mob_once(id: int, cond: bool, action: String) -> void:
	if not cond or _gun_step >= 0 and (_gun_step & (1 << id)) != 0:
		return
	_gun_step |= (1 << id)
	if action == "hud_toast_cancel":
		hud.show_toast("换弹中途切枪：取消换弹，未装弹药保留")
	elif action == "spawn_sg_pack":
		_sg_spawn_pack([
			Vector3(-1.8, 0.0, -5.6), Vector3(0.2, 0.0, -6.4), Vector3(1.9, 0.0, -5.8),
			Vector3(-0.9, 0.0, -8.0), Vector3(2.7, 0.0, -7.6), Vector3(-2.8, 0.0, -7.4),
		])
	elif action == "spawn_melee":
		# 在近处刷两只可劈砍丧尸（放在角色前方 2.2m，别贴太近）
		var fwd := Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
		for o in [-0.7, 0.7]:
			var side := Vector3(-fwd.z, 0.0, fwd.x)
			var tz := spawn_zombie("walker", player.global_position + fwd * 2.3 + side * float(o), false)
			if tz != null:
				tz.player = null
				tz.aggro_range = 0.0
				_gun_targets.append(tz)
	else:
		hud.trigger_ui(action)

func _process(delta: float) -> void:
	_time += delta
	if mapoverview_mode:
		_run_mapoverview(delta)
		return
	if player != null:
		_update_occlusion()
		_update_roof_fade(delta)
	if showcase_mode and cam != null and player != null:
		_run_showcase(delta)
		return
	if faceshot_mode and cam != null and player != null:
		_run_faceshot(delta)
		return
	if hairshot_mode and cam != null and player != null:
		_run_hairshot(delta)
		return
	if zomdemo_mode and cam != null and _zom_w != null:
		_run_zomdemo(delta)
		return
	if zomidle_mode and cam != null and _zom_w != null:
		_run_zomidle(delta)
		return
	if zomwalk_mode and cam != null and _zom_w != null:
		_run_zomwalk(delta)
		return
	if zomdown_mode and cam != null and _zom_w != null:
		_run_zomdown(delta)
		return
	if mapdemo_mode and cam != null:
		_run_mapdemo(delta)
		return
	if topmove_mode and cam != null and player != null:
		_run_topmove(delta)
	if topgather_mode and cam != null and player != null:
		_run_topgather(delta)
	if topidle_mode and cam != null and player != null:
		_run_topidle(delta)
	if topcrouch_mode and cam != null and player != null:
		_run_topcrouch(delta)
	if topslash_mode and cam != null and player != null:
		_run_topslash(delta)
	if topkick_mode and cam != null and player != null:
		_run_topkick(delta)
	if topwalk_mode and cam != null and player != null:
		_run_topwalk(delta)
	if topdown_mode and cam != null and player != null:
		_run_topdown(delta)
	if gunpose_mode and cam != null and player != null:
		_run_gunpose(delta)
		return
	if topgun_mode and cam != null and player != null:
		_run_topgun(delta)
	if mobgun_mode and cam != null and player != null:
		_run_mobgun(delta)
		if mobgun_close:
			return
	if sgdemo_mode and cam != null and player != null:
		_run_sgdemo(delta)
		if sgdemo_close:
			if not player.demo_control:
				player.touch_move = hud.move_vec
				player.touch_fire = hud.fire_held
			return
	if slashrange_mode and cam != null and player != null:
		_run_slashrange(delta)
		return
	if mlock_mode and cam != null and player != null:
		_run_mlock(delta)
	if survival_mode and cam != null and player != null:
		_run_survival(delta)
	if lootclose_mode and cam != null and player != null:
		_run_lootclose_step(delta)
	if toolb_mode and cam != null and player != null:
		_run_toolb(delta)
	if zomlife_mode and cam != null and player != null:
		_run_zomlife(delta)
	if builddemo_mode and cam != null and player != null:
		_run_builddemo(delta)
	if floordemo_mode and cam != null and player != null:
		_run_floordemo(delta)
	if goredemo_mode and cam != null and player != null:
		_run_goredemo(delta)
	if atmoshot_mode and cam != null and player != null:
		_run_atmoshot(delta)
	if cratedemo_mode and cam != null and player != null:
		_run_cratedemo(delta)
	if cardemo_mode and cam != null and player != null:
		_run_cardemo(delta)
	if lightdemo_mode and cam != null and player != null:
		_run_lightdemo(delta)
	if mapsweep_mode and cam != null and player != null:
		_run_mapsweep(delta)
	if toolclose_mode and cam != null and player != null:
		_run_toolclose_step(delta)
	if uidemo_mode and cam != null and player != null:
		_run_uidemo(delta)
	if geardemo_mode and cam != null and player != null:
		_run_geardemo(delta)
	if bagdemo_mode and cam != null and player != null:
		_run_bagdemo(delta)
	if bagshot_mode and cam != null and player != null:
		_run_bagshot(delta)
	if hudshot_mode and cam != null and player != null:
		_run_hudshot(delta)
	if savedemo_mode and cam != null and player != null:
		_run_savedemo(delta)
	if noisedemo_mode and cam != null and player != null:
		_run_noisedemo(delta)
	if fogdemo_mode and cam != null and player != null:
		_run_fogdemo(delta)
	if worlddemo_mode and cam != null and player != null:
		_run_worlddemo(delta)
	if gatherbardemo_mode and cam != null and player != null:
		_run_gatherbardemo(delta)
	if attrdemo_mode and cam != null and player != null:
		_run_attrdemo(delta)
	if equipdemo_mode and cam != null and player != null:
		_run_equipdemo(delta)
	if (_stations.size() > 0) and hud != null and player != null:
		_update_stations(delta)
	if hud != null and player != null:
		_tick_fog(delta)
		_update_fire_prompt()
		if active_region_id != 0 and region_map != null and not hud.world_open and not worlddemo_mode and not player.demo_control:
			_tick_region_exit(delta)
	if stationdemo_mode and cam != null and player != null:
		_run_stationdemo(delta)
	if gearshot_mode and cam != null and player != null:
		_run_gearshot(delta)
	if hud != null and player != null and not showcase_mode:
		if active_region_id != 0 and not hud.world_open:
			hud.prompt = ""
			if region_map != null and player != null:
				var lp2 := Vector2(player.global_position.x - region_map.position.x, player.global_position.z - region_map.position.z)
				if lp2.distance_to(region_map.exit_local) <= 7.5:
					hud.prompt = "南侧绿牌出口 → 返回营地（或按 M 打开世界地图）"
		else:
			hud.prompt = "" if hud.build_open else player.gather_prompt
	if hud != null and player != null and not player.demo_control:
		player.touch_move = hud.move_vec
		player.touch_fire = hud.fire_held and not hud.build_open and not hud.world_open
		player.ui_block_mouse = hud._mouse_ui or hud._joy_id == -2 or hud._fire_id == -2 or hud.build_open
	if _survival_core_on and cam != null and player != null:
		_update_survival(delta)
	if cam != null and player != null:
		var target := player.global_position + CAM_OFFSET
		if CAM_LAG_ENABLED:
			target -= player.velocity * CAM_LAG_TIME
		_cam_pos = _cam_pos.lerp(target, 1.0 - exp(-7.5 * delta))
		cam.global_position = _cam_pos
		cam.look_at(player.global_position + Vector3(0.0, CAM_LOOK_Y, 0.0), Vector3.UP)
		if _shake > 0.0:
			_shake = maxf(0.0, _shake - delta * 4.0)
			cam.h_offset = sin(_time * 61.0) * 0.18 * _shake
		if cratedemo_mode:
			_run_cratedemo_cam(delta)
		if cardemo_mode:
			_run_cardemo_cam(delta)
		if lootclose_mode:
			_run_lootclose_cam(delta)
			cam.v_offset = sin(_time * 53.0 + 1.3) * 0.16 * _shake
		elif gearshot_mode:
			_run_gearshot_cam(delta)
			cam.h_offset = 0.0
			cam.v_offset = 0.0
		elif toolclose_mode:
			_run_toolclose_cam(delta)
			cam.h_offset = 0.0
			cam.v_offset = 0.0
		elif "--gcam" in OS.get_cmdline_user_args():
			var gf: Vector3 = player.facing.normalized()
			var gr := Vector3(-gf.z, 0.0, gf.x)
			cam.global_position = player.global_position + gr * 3.0 - gf * 1.1 + Vector3(0.0, 2.4, 0.0)
			cam.look_at(player.global_position + Vector3(0.0, 0.80, 0.0) + gf * 0.30, Vector3.UP)
			cam.h_offset = 0.0
			cam.v_offset = 0.0
		else:
			cam.h_offset = 0.0
			cam.v_offset = 0.0
# —— 柴刀去刀光与命中范围验收（--slashrange）——
func _setup_slashrange() -> void:
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	for r in get_tree().get_nodes_in_group("resources"):
		if (r as Node3D).global_position.distance_to(Vector3(0.0, 0.0, 1.0)) < 6.5:
			r.queue_free()
	player.global_position = Vector3(0.0, 0.0, 1.0)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.model.equip_weapon("machete")
	player.model.set_gun_aim(false)
	player.auto_face_assist = false   # 固定朝北，精确验证扇形边界不被自动转身干扰
	player.show_hit_range = true
	if hud != null:
		hud.show_toast("琥珀扇形 = 候选范围 · 绿圈 = 本刀唯一目标")

	# 测试靶：A/B/C/D 四只全部挤在正前扇形内（验证一次只掉 A 一只的血），E 距离外、F 角度外、G 背后（全程不动）
	var specs := [
		["A", 1.05, 0.0],
		["B", 1.35, -25.0],
		["C", 1.38, 26.0],
		["D", 1.62, -44.0],
		["E", 2.10, 8.0],
		["F", 1.30, -78.0],
		["G", 1.10, 125.0],
	]
	for sp in specs:
		var d: float = sp[1]
		var rad := deg_to_rad(float(sp[2]))
		var home: Vector3 = player.global_position + Vector3(sin(rad), 0.0, -cos(rad)) * d
		var z := spawn_zombie("walker", home, false)
		if z != null:
			z.player = null
			z.aggro_range = 0.0
			z.max_hp = 100000.0
			z.hp = 100000.0
			z.yaw = PI
			z.rotation.y = PI
			z.facing = Vector3(0.0, 0.0, 1.0)
			if z._bar != null:
				z._bar.visible = false
			z.set_meta("sr_home", home)
			z.set_meta("sr_tag", sp[0])
			z.set_meta("sr_d0", home)
			# 2D 字母角标钉在怪身侧固定屏幕偏移处，绝不与头顶上升的伤害飘字重叠
			var lb := Label.new()
			lb.text = String(sp[0])
			lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lb.add_theme_font_size_override("font_size", 24)
			lb.add_theme_constant_override("outline_size", 8)
			lb.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05, 0.96))
			if hud != null:
				hud.add_child(lb)
			z.set_meta("sr_lbl", lb)
			_sr_dummies.append(z)
	_build_slash_range_gizmo()
	# 绿色目标圈：实时标出本次单体挥砍选中的唯一目标（半径大于怪身体，不被腿遮挡）
	_sr_ring = MeshInstance3D.new()
	var ring_pts := PackedVector3Array()
	for i in range(48):
		var a0 := TAU * float(i) / 48.0
		var a1 := TAU * float(i + 1) / 48.0
		_quad_strip(ring_pts, Vector3(sin(a0) * 0.62, 0.0, -cos(a0) * 0.62), Vector3(sin(a0) * 0.74, 0.0, -cos(a0) * 0.74), Vector3(sin(a1) * 0.62, 0.0, -cos(a1) * 0.62), Vector3(sin(a1) * 0.74, 0.0, -cos(a1) * 0.74))
	var ram := ArrayMesh.new()
	var rarr := []
	rarr.resize(Mesh.ARRAY_MAX)
	rarr[Mesh.ARRAY_VERTEX] = ring_pts
	ram.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rarr)
	_sr_ring.mesh = ram
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_color = Color(0.35, 1.0, 0.45, 1.0)
	_sr_ring.material_override = rmat
	add_child(_sr_ring)
	cam.global_position = player.global_position + CAM_OFFSET
	cam.look_at(player.global_position + Vector3(0.0, 0.3, 0.0), Vector3.UP)


func _build_slash_range_gizmo() -> void:
	_sr_gizmo = Node3D.new()
	_sr_gizmo.name = "SlashRangeGizmo"
	_sr_gizmo.position = Vector3(0.0, 0.035, 0.0)
	player.add_child(_sr_gizmo)

	# 扇形填充面（角色本地 -Z 为正前方，半角 ATTACK_HALF_ARC，半径 ATTACK_RANGE）
	var fan_pts := PackedVector3Array()
	var r: float = player.ATTACK_RANGE
	var ha: float = player.ATTACK_HALF_ARC
	var seg := 48
	for i in range(seg):
		var t0 := -ha + (2.0 * ha) * float(i) / float(seg)
		var t1 := -ha + (2.0 * ha) * float(i + 1) / float(seg)
		fan_pts.append(Vector3.ZERO)
		fan_pts.append(Vector3(sin(t0) * r, 0.0, -cos(t0) * r))
		fan_pts.append(Vector3(sin(t1) * r, 0.0, -cos(t1) * r))
	_sr_fill_mat = StandardMaterial3D.new()
	_sr_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sr_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sr_fill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sr_fill_mat.albedo_color = Color(1.0, 0.76, 0.22, 0.18)
	_sr_fill_mat.disable_receive_shadows = true
	var fan_mi := MeshInstance3D.new()
	var am := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = fan_pts
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	fan_mi.mesh = am
	fan_mi.material_override = _sr_fill_mat
	_sr_gizmo.add_child(fan_mi)

	# 亮描边：外圆弧带 + 两侧半径线 + 内贴身圆环
	var edge_pts := PackedVector3Array()
	var bw := 0.022
	# 外圆弧带
	for i in range(seg):
		var t0 := -ha + (2.0 * ha) * float(i) / float(seg)
		var t1 := -ha + (2.0 * ha) * float(i + 1) / float(seg)
		var a0 := Vector3(sin(t0), 0.0, -cos(t0))
		var a1 := Vector3(sin(t1), 0.0, -cos(t1))
		_quad_strip(edge_pts, a0 * (r - bw), a0 * (r + bw), a1 * (r - bw), a1 * (r + bw))
	# 两条侧边（从圆心到外弧）
	for th in [-ha, ha]:
		var dir_v := Vector3(sin(th), 0.0, -cos(th))
		var perp := Vector3(cos(th), 0.0, sin(th)) * bw
		_quad_strip(edge_pts, perp, -perp, dir_v * r + perp, dir_v * r - perp)
	# 内圆环（0.42m 贴身保护圈）
	var ir: float = player.ATTACK_INNER_RADIUS
	for i in range(32):
		var p0 := TAU * float(i) / 32.0
		var p1 := TAU * float(i + 1) / 32.0
		var v0 := Vector3(sin(p0), 0.0, -cos(p0))
		var v1 := Vector3(sin(p1), 0.0, -cos(p1))
		_quad_strip(edge_pts, v0 * (ir - bw * 0.6), v0 * (ir + bw * 0.6), v1 * (ir - bw * 0.6), v1 * (ir + bw * 0.6))
	_sr_edge_mat = StandardMaterial3D.new()
	_sr_edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sr_edge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sr_edge_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sr_edge_mat.albedo_color = Color(1.0, 0.84, 0.34, 0.85)
	_sr_edge_mat.disable_receive_shadows = true
	var edge_mi := MeshInstance3D.new()
	var am2 := ArrayMesh.new()
	var arr2 := []
	arr2.resize(Mesh.ARRAY_MAX)
	arr2[Mesh.ARRAY_VERTEX] = edge_pts
	am2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
	edge_mi.mesh = am2
	edge_mi.material_override = _sr_edge_mat
	_sr_gizmo.add_child(edge_mi)



func _quad_strip(out: PackedVector3Array, p0: Vector3, p1: Vector3, q0: Vector3, q1: Vector3) -> void:
	out.append(p0)
	out.append(q0)
	out.append(p1)
	out.append(p1)
	out.append(q0)
	out.append(q1)


func _run_slashrange(delta: float) -> void:
	_sr_t += delta
	var t := _sr_t
	# 测试靶钉在原地（不吃击退位移、不掉血死亡，只跳伤害数字便于核对命中次数）
	# 5.8–6.8s 最近靶 A 退到 2.6m 外（脱离范围），下一刀应自动改打新的最近靶 B
	for z in _sr_dummies:
		if is_instance_valid(z):
			if String(z.get_meta("sr_tag")) == "A":
				var base_p: Vector3 = Vector3(0.0, 0.0, 1.0)
				var k := smoothstep(5.8, 6.8, t)
				var fwd_d := lerpf(1.05, 2.60, k)
				z.set_meta("sr_home", base_p + Vector3(0.0, 0.0, -1.0) * fwd_d)
			z.global_position = z.get_meta("sr_home")
			z._knock = Vector3.ZERO
			z.velocity = Vector3.ZERO
			z.yaw = PI
			z.rotation.y = PI
			z.facing = Vector3(0.0, 0.0, 1.0)

	# 扇形网格跟随开关与每次挥砍判定瞬间高亮闪烁
	if _sr_gizmo != null:
		_sr_gizmo.visible = player.show_hit_range
		var fl := clampf(player._hit_flash / 0.20, 0.0, 1.0)
		_sr_fill_mat.albedo_color = Color(1.0, lerpf(0.78, 0.52, fl), lerpf(0.24, 0.16, fl), 0.23 + 0.20 * fl)
		_sr_edge_mat.albedo_color = Color(1.0, lerpf(0.84, 0.62, fl), 0.34, 0.85)

	if _sr_ring != null:
		var sel: Node3D = player.pick_melee_target()
		_sr_ring.visible = sel != null and player.show_hit_range
		if sel != null:
			_sr_ring.global_position = Vector3(sel.global_position.x, 0.05, sel.global_position.z)
		for z in _sr_dummies:
			if is_instance_valid(z) and z.has_meta("sr_lbl"):
				var lb: Label = z.get_meta("sr_lbl")
				var sp2: Vector2 = cam.unproject_position(z.global_position + Vector3(0.0, 1.25, 0.0))
				lb.position = sp2 + Vector2(-40.0, -14.0)
				lb.add_theme_color_override("font_color", Color(0.32, 1.0, 0.42) if z == sel else Color(1.0, 0.88, 0.45))

	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)

	# 固定节奏挥砍（间隔 1.5s > ATTACK_DUR 0.88s，不卡冷却）
	var swing_times := [1.4, 2.9, 4.4, 8.2, 9.7, 11.2]
	for i in range(swing_times.size()):
		if t >= float(swing_times[i]) and (_sr_mask & (1 << i)) == 0:
			_sr_mask |= (1 << i)
			player.try_attack()

	if t >= 0.3 and _sr_stage == 0:
		_sr_stage = 1
		hud.show_toast("扇形内挤了 4 只：每刀只打最近 1 只（绿圈）")
	elif t >= 5.6 and _sr_stage == 1:
		_sr_stage = 2
		for z in _sr_dummies:
			if is_instance_valid(z):
				_sr_s1_hp[String(z.get_meta("sr_tag"))] = float(z.hp)
		hud.show_toast("最近目标退开后：自动改打新的最近目标")
	elif t >= 12.5 and _sr_stage == 2:
		_sr_stage = 3
		var s1_parts: Array = []
		var s2_parts: Array = []
		for z in _sr_dummies:
			if is_instance_valid(z):
				var tag := String(z.get_meta("sr_tag"))
				var l1 := 100000.0 - float(_sr_s1_hp.get(tag, 100000.0))
				var l2 := float(_sr_s1_hp.get(tag, z.hp)) - float(z.hp)
				s1_parts.append("%s:%.0f" % [tag, l1])
				s2_parts.append("%s:%.0f" % [tag, l2])
		print("SR_RESULT stage1_loss=[%s] stage2_loss=[%s]" % [", ".join(s1_parts), ", ".join(s2_parts)])

	# 正式游戏镜头偏移（与默认玩法相机一致）
	cam.global_position = cam.global_position.lerp(player.global_position + CAM_OFFSET, clampf(delta * 6.0, 0.0, 1.0))
	cam.look_at(player.global_position + Vector3(0.0, 0.3, 0.0), Vector3.UP)


# —— 近战锁定最近的怪验收（--mlock，正式俯视角 + 手机 HUD + 真实按住开火输入路径）——
func _setup_mlock() -> void:
	player.demo_control = false
	player.auto_face_assist = true
	player.show_hit_range = false
	player.global_position = Vector3(0.0, 0.0, 1.0)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.model.equip_weapon("machete")
	player.model.set_gun_aim(false)
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	for r in get_tree().get_nodes_in_group("resources"):
		if (r as Node3D).global_position.distance_to(player.global_position) < 10.0:
			r.queue_free()
	if not player.hit_landed.is_connected(_on_mlock_hit):
		player.hit_landed.connect(_on_mlock_hit)
	_spawn_mlock_ring([15.0, 120.0, 210.0, 300.0], 3.0)
	_cam_pos = player.global_position + CAM_OFFSET


func _spawn_mlock_ring(angles: Array, radius: float) -> void:
	for a_deg in angles:
		var r := deg_to_rad(float(a_deg))
		var p: Vector3 = player.global_position + Vector3(sin(r), 0.0, -cos(r)) * radius
		spawn_zombie("walker", p, true)


func _on_mlock_hit() -> void:
	var t: Node3D = player.last_melee_target
	if t == null or not is_instance_valid(t):
		return
	_mlock_hits += 1
	var tp: Vector3 = t.global_position
	tp.y = 0.0
	var dt := tp.distance_to(Vector3(player.global_position.x, 0.0, player.global_position.z))
	# 若命中时目标已被砍掉、此刻在场最近活怪离玩家近得多，记为非最近命中（扣除目标死亡/击退口径差 0.15m）
	var nearest_d := INF
	for z in get_tree().get_nodes_in_group("zombies"):
		if z.dead:
			continue
		var zp: Vector3 = z.global_position - player.global_position
		zp.y = 0.0
		nearest_d = minf(nearest_d, zp.length())
	if t.dead:
		return   # 若这一刀把目标砍死了，t 尸体位置仍是被砍前的位置（击退尚未位移）
	if dt > nearest_d + 0.15:
		_mlock_non_nearest += 1


func _run_mlock(delta: float) -> void:
	_mlock_t += delta
	var t := _mlock_t
	player.hp = minf(player.MAX_HP, player.hp + 26.0 * delta)   # 仅演示续航防围死，不改游戏真实伤害/血量上限
	if t >= 0.22 and t - delta < 0.22:
		hud._touch_down(1, hud._joy_c())
	var fire_times := {0.35: 1, 6.4: 2, 11.2: 4}
	for k in fire_times.keys():
		if t >= float(k) and (_mlock_mask & int(fire_times[k])) == 0:
			_mlock_mask |= int(fire_times[k])
			hud._touch_down(0, hud._fire_c())

	# 左手摇杆风筝走位：有怪贴近到 2.35m 内时沿合斥力方向边退边打（走真实 _joy_id 触控与摇杆旋钮）
	if t >= 0.3 and t < 16.2 and hud._joy_id == 1:
		var away := Vector3.ZERO
		var nearest_d := INF
		for z in get_tree().get_nodes_in_group("zombies"):
			if z.dead:
				continue
			var zp: Vector3 = z.global_position - player.global_position
			zp.y = 0.0
			var d := zp.length()
			nearest_d = minf(nearest_d, d)
			if d < 3.2 and d > 0.05:
				away -= zp.normalized() * (3.2 - d)
		if nearest_d < 2.35 and away.length() > 0.05:
			var dir2 := Vector2(away.x, away.z).normalized()
			hud._update_joy_vec(hud._joy_c() + dir2 * 40.0)
		else:
			hud._update_joy_vec(hud._joy_c())

	if t >= 0.4 and _mlock_stage == 0:
		_mlock_stage = 1
		hud.show_toast("近战锁定最近的怪：走位中也只砍最近那只")
	elif t >= 6.5 and _mlock_stage == 1:
		_mlock_stage = 2
		_spawn_mlock_ring([40.0, 165.0, 275.0], 3.4)
		hud.show_toast("侧面新怪包抄：自动切锁新的最近目标")
	elif t >= 11.2 and _mlock_stage == 2:
		_mlock_stage = 3
		_spawn_mlock_ring([80.0, 200.0, 320.0], 3.4)
	elif t >= 16.5 and _mlock_stage == 3:
		_mlock_stage = 4
		hud._touch_up(1)
		hud._touch_up(0)
		print("MLOCK_RESULT kills=%d hit_events=%d non_nearest_hits=%d hp=%.1f" % [kills, _mlock_hits, _mlock_non_nearest, player.hp])


# ———————————————— 生存循环 A：掉落/木箱搜刮 + 拾取入包 + 绷带回血/罐头 + 简易制作 ————————————————
func _setup_survival() -> void:
	_surv_streams = {
		"bandage": load("res://assets/audio/bandage_wrap.wav"),
		"craft": load("res://assets/audio/craft_done.wav"),
		"crate": load("res://assets/audio/crate_open.wav"),
	}
	for i in 2:
		var ap := AudioStreamPlayer.new()
		ap.volume_db = -3.0
		add_child(ap)
		_sfx_surv.append(ap)
	if not player.healed.is_connected(_on_player_healed):
		player.healed.connect(_on_player_healed)
	hud.crates_ref = _crates
	if cam != null:
		hud.cam = cam

	_survival_core_on = survival_mode or not (
		demo_mode or lootclose_mode or slashrange_mode or mlock_mode or mobgun_mode or sgdemo_mode
		or mapdemo_mode or zomdemo_mode or zomidle_mode or zomwalk_mode or zomdown_mode
		or gunpose_mode or topgun_mode or topwalk_mode or topdown_mode or toolclose_mode or geardemo_mode or geartest_mode or gearshot_mode or bagtest_mode or bagdemo_mode or bagshot_mode or hudshot_mode or gatherbar_mode or gatherbardemo_mode
		or builddemo_mode or buildtest_mode or goredemo_mode or goretest_mode or atmoshot_mode or cratedemo_mode or cardemo_mode or lightdemo_mode
		or stationtest_mode or stationdemo_mode or floordemo_mode or floortest_mode
		or noisetest_mode or noisedemo_mode or fogtest_mode or fogdemo_mode
	)
	if _survival_core_on or stationtest_mode or stationdemo_mode:
		if (_survival_core_on and not stationtest_mode and not stationdemo_mode) or stationdemo_mode:
			_setup_stations()
	if not _survival_core_on:
		return
	_survival_loot_on = true
	if survival_mode:
		_spawn_crate_at(Vector3(3.4, 0.0, -2.8), 11)
		_spawn_crate_at(Vector3(10.5, 0.0, 5.5), 23)
	else:
		var pts := [Vector2(3.2, -3.4), Vector2(-3.8, 4.8), Vector2(9.5, 2.8), Vector2(11.8, -8.2), Vector2(-6.5, -6.5), Vector2(-7.0, -15.5), Vector2(-18.5, -3.0), Vector2(15.5, 6.5), Vector2(-12.0, 12.5), Vector2(20.0, -15.0),
			Vector2(53.2, -26.6), Vector2(57.4, -24.6), Vector2(52.1, -30.1), Vector2(45.4, -33.5)]   # v0.66 加油站的 4 只（店里 2 + 棚下 1 + 油罐旁 1）
		for i in pts.size():
			_spawn_crate_at(Vector3(pts[i].x, 0.0, pts[i].y), i + 3)
	hud.crates_ref = _crates


func _spawn_crate_at(pos: Vector3, seed_v: int) -> Node3D:
	var c: Node3D = LootCrateScript.new()
	add_child(c)
	c.global_position = Vector3(pos.x, 0.0, pos.z)
	c.setup_crate(seed_v)
	_crates.append(c)
	return c


func _play_surv_sfx(key: String, vol_db: float = -4.0) -> void:
	if _sfx_surv.is_empty() or not _surv_streams.has(key):
		return
	var ap: AudioStreamPlayer = _sfx_surv[_sfx_surv_idx % _sfx_surv.size()]
	_sfx_surv_idx += 1
	ap.stream = _surv_streams[key]
	ap.volume_db = vol_db
	ap.play()


func _on_player_healed(amt: float, kind: String) -> void:
	_play_surv_sfx("bandage", -4.0)
	FX3D.spawn_number(self, player.global_position + Vector3(0.0, 2.3, 0.0), "+%d 生命" % int(amt), Color(0.42, 1.0, 0.52), hud.font, 64)
	FX3D.burst(self, player.global_position + Vector3(0.0, 1.0, 0.0), Color(0.55, 1.0, 0.62), 16, 2.6, 0.04, 0.5, -4.0, Vector3(0.0, 1.4, 0.0), 70.0)
	hud.push_pickup("恢复 +%d 生命（%s）" % [int(amt), "绷带" if kind == "bandage" else "罐头"], Color(0.45, 1.0, 0.56))
	if kind == "bandage":
		_sv_stats["bandage_heals"] = int(_sv_stats["bandage_heals"]) + 1
	else:
		_sv_stats["food_heals"] = int(_sv_stats["food_heals"]) + 1


func _craft_reward_text(rid: String) -> String:
	match rid:
		"bandage": return "+1 绷带"
		"ammo_box": return "+30 弹药"
	if player != null and player.last_craft_text != "":
		return player.last_craft_text
	return "制作完成"


func _loot_col(kind: String) -> Color:
	match kind:
		"cloth": return Color(0.72, 0.80, 0.52)
		"parts": return Color(0.72, 0.80, 0.92)
		"bandage": return Color(0.55, 1.0, 0.62)
		"food": return Color(1.0, 0.78, 0.38)
	return Color(0.95, 0.93, 0.86)


# ———————————————— v0.86 拾取 / 搜尸（同步 2D 规范） ————————————————
func _set_interact_target(t: Node, kind: String) -> void:
	if player == null:
		return
	if t != null and (not is_instance_valid(t) or t.is_queued_for_deletion()):
		t = null
		kind = ""
	for gp in _ground_pickups:
		if gp != null and is_instance_valid(gp):
			gp.set_highlight(kind == "pickup" and gp == t)
	for zz in get_tree().get_nodes_in_group("zombies"):
		if zz != null and is_instance_valid(zz) and zz.has_method("set_corpse_highlight"):
			zz.set_corpse_highlight(kind == "corpse" and zz == t)
	player.interact_target = t
	player.interact_kind = kind if t != null else ""


func _clear_interact() -> void:
	_set_interact_target(null, "")


## 每帧：尸体到期未搜完 → 剩余先摊地上；再算最近的可交互目标（战斗优先：2.6m 内有活丧尸就不弹拾取/搜尸）
func _update_ground_interact() -> void:
	for i in range(_ground_pickups.size() - 1, -1, -1):
		var gp0 = _ground_pickups[i]
		if gp0 == null or not is_instance_valid(gp0) or gp0.is_queued_for_deletion():
			_ground_pickups.remove_at(i)
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == null or not is_instance_valid(z) or not z.dead:
			continue
		if not z.corpse_spilled and float(z._dead_t) >= Zombie3D.CORPSE_LINGER and z.corpse_loot.size() > 0:
			z.corpse_spilled = true
			z.set_corpse_highlight(false)
			var leftovers: Array = z.corpse_loot.duplicate()
			z.corpse_loot.clear()
			for j in leftovers.size():
				var e: Dictionary = leftovers[j]
				_spawn_ground_pickup(String(e["id"]), int(e["n"]), z.global_position + Vector3(0.0, 0.35, 0.0), j)
			if _loot_mode == "corpse" and _loot_corpse == z:
				_close_loot_window()
				if hud != null:
					hud.show_toast("尸体快消失了 — 剩下的东西已经摊到地上，按主键拾取")
	if player == null or hud == null:
		return
	if player.dead or player.hp <= 0.0 or hud.world_open or hud.loot_open or hud.bag_open or hud.attr_open or hud.station_open or hud.build_open or player.is_healing() or (player._swing_t > 0.0 and player._swing_mode == "kick"):
		_set_interact_target(null, "")
		return
	# LDoE 战斗优先：近身有活丧尸 → 主键先打怪
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == null or not is_instance_valid(z) or z.dead:
			continue
		var dz := Vector2(z.global_position.x - player.global_position.x, z.global_position.z - player.global_position.z).length()
		if dz <= INTERACT_THREAT_R:
			_set_interact_target(null, "")
			return
	var best: Node = null
	var best_kind := ""
	var best_d := 999.0
	for gp in _ground_pickups:
		if gp == null or not is_instance_valid(gp) or gp.is_queued_for_deletion():
			continue
		var d := Vector2(gp.global_position.x - player.global_position.x, gp.global_position.z - player.global_position.z).length()
		if d <= PICKUP_REACH and d < best_d:
			best_d = d
			best = gp
			best_kind = "pickup"
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == null or not is_instance_valid(z) or not z.dead or z.corpse_spilled:
			continue
		if z.corpse_loot.size() <= 0 or float(z._dead_t) >= Zombie3D.CORPSE_LINGER:
			continue
		var d2 := Vector2(z.global_position.x - player.global_position.x, z.global_position.z - player.global_position.z).length()
		if d2 <= CORPSE_REACH and d2 < best_d:
			best_d = d2
			best = z
			best_kind = "corpse"
	# v0.86.2 开过的补给箱里还有没拿完的东西：走近按主键「搜箱」重新打开拾取窗口
	for cr in _crates:
		if cr == null or not is_instance_valid(cr) or not cr.looted or cr.loot.is_empty():
			continue
		var d3 := Vector2(cr.global_position.x - player.global_position.x, cr.global_position.z - player.global_position.z).length()
		if d3 <= CORPSE_REACH and d3 < best_d:
			best_d = d3
			best = cr
			best_kind = "crate"
	_set_interact_target(best, best_kind)


func _on_player_interact(kind: String, target: Node) -> void:
	if player == null or target == null or not is_instance_valid(target):
		return
	if kind == "pickup" and target.get_script() == Pickup3DScript:
		_open_loot_ground(target)
	elif kind == "corpse":
		_open_loot_corpse(target)
	elif kind == "crate":
		_open_loot_crate(target)


func _loot_entries() -> Array:
	var out: Array = []
	if _loot_mode == "corpse":
		if _loot_corpse != null and is_instance_valid(_loot_corpse):
			for e in _loot_corpse.corpse_loot:
				out.append({"id": String(e["id"]), "n": int(e["n"])})
	elif _loot_mode == "ground":
		for p in _loot_pickups:
			if p != null and is_instance_valid(p) and not p.is_queued_for_deletion():
				out.append({"id": String(p.id), "n": int(p.n), "ref": p})
	elif _loot_mode == "crate":
		if _loot_crate != null and is_instance_valid(_loot_crate):
			for e in _loot_crate.loot:
				out.append({"id": String(e["id"]), "n": int(e["n"])})
	return out


func _close_other_panels() -> void:
	if hud == null:
		return
	if hud.bag_open:
		hud.close_bag()
	if hud.attr_open:
		hud.close_attr()
	if hud.station_open:
		hud.close_station()
	if hud.build_open and build_sys != null:
		build_sys.close_build()


## v0.86 照《明日之后》：走近按主键「搜尸」→ 打开拾取窗口，先看清尸体里有哪些物品，再逐件点拿 / 全部拾取
func _open_loot_corpse(z: Node) -> void:
	if z == null or not is_instance_valid(z) or not z.dead or hud == null:
		return
	if z.corpse_loot.size() <= 0:
		hud.show_toast("尸体里没什么可拿的了")
		z.set_corpse_highlight(false)
		return
	_close_other_panels()
	_loot_mode = "corpse"
	_loot_corpse = z
	_loot_crate = null
	_loot_pickups.clear()
	_loot_seq = 0
	z.set_corpse_highlight(false)
	hud.open_loot(_loot_entries(), z.corpse_kind_title())
	_clear_interact()


## 走近按主键「拾取」→ 打开拾取窗口，列出附近地上的物资（一件/一箱散落的一簇），点哪件拿哪件
func _open_loot_ground(p: Node3D) -> void:
	if p == null or not is_instance_valid(p) or p.is_queued_for_deletion() or hud == null:
		return
	_close_other_panels()
	var cluster: Array = []
	for gp in _ground_pickups:
		if gp == null or not is_instance_valid(gp) or gp.is_queued_for_deletion():
			continue
		var d := Vector2(gp.global_position.x - p.global_position.x, gp.global_position.z - p.global_position.z).length()
		if d <= 1.45:
			cluster.append(gp)
	if cluster.is_empty():
		return
	cluster.sort_custom(func(a, b) -> bool:
		var da := Vector2(a.global_position.x - p.global_position.x, a.global_position.z - p.global_position.z).length()
		var db := Vector2(b.global_position.x - p.global_position.x, b.global_position.z - p.global_position.z).length()
		return da < db)
	if cluster.size() > 8:
		cluster.resize(8)
	_loot_mode = "ground"
	_loot_corpse = null
	_loot_crate = null
	_loot_pickups = cluster
	_loot_seq = 0
	for gp in _ground_pickups:
		if gp != null and is_instance_valid(gp):
			gp.set_highlight(false)
	hud.open_loot(_loot_entries(), "地上的物资")
	_clear_interact()


func _close_loot_window(save: bool = false) -> void:
	if hud != null and hud.loot_open:
		hud.close_loot()
	_loot_mode = ""
	_loot_corpse = null
	_loot_crate = null
	_loot_pickups.clear()
	if save and _normal_play:
		save_now("", true)


func _loot_take(i: int) -> bool:
	if hud == null or not hud.loot_open:
		return false
	var es := _loot_entries()
	if i < 0 or i >= es.size():
		return false
	var e: Dictionary = es[i]
	var id := String(e["id"])
	var n := int(e["n"])
	var nm := String(Player3D.ITEM_NAMES.get(id, id))
	var place := "尸体里" if _loot_mode == "corpse" else ("箱子里" if _loot_mode == "crate" else "地上")
	if not player.bag_can_add(id, n):
		hud.loot_set_feedback("背包满了 — %s 先留在%s" % [nm, place], false)
		return false
	player.add_item(id, n)
	_loot_seq += 1
	if _sfx_pick != null and is_instance_valid(_sfx_pick):
		_sfx_pick.play()
	var verb := "拾取" if _loot_mode == "ground" else "拿取"
	hud.push_pickup("+%s：%s×%d" % [verb, nm, n], _loot_col(id))
	FX3D.spawn_number(self, player.global_position + Vector3(0.0, 2.05 + 0.30 * float((_loot_seq - 1) % 6), 0.0), "+%s：%s×%d" % [verb, nm, n], _loot_col(id), hud.font, 40)
	player.add_prof("gather", 6)
	if _loot_mode == "corpse":
		if _loot_corpse != null and is_instance_valid(_loot_corpse):
			_loot_corpse.corpse_loot.remove_at(i)
	elif _loot_mode == "crate":
		if _loot_crate != null and is_instance_valid(_loot_crate):
			_loot_crate.loot.remove_at(i)
	else:
		var p = e.get("ref", null)
		if p != null and is_instance_valid(p):
			_ground_pickups.erase(p)
			_loot_pickups.erase(p)
			p.queue_free()
		player.add_noise(float(Player3D.NOISE_GAIN["loot"]))
	var es2 := _loot_entries()
	if es2.is_empty():
		var was_corpse: bool = _loot_mode == "corpse"
		var was_crate: bool = _loot_mode == "crate"
		if was_corpse and _loot_corpse != null and is_instance_valid(_loot_corpse):
			_loot_corpse.set_corpse_highlight(false)
		hud.show_toast("搜完了：尸体空了" if was_corpse else ("搜完了：箱子空了" if was_crate else "拾取完了"))
		_close_loot_window()
	else:
		hud.set_loot_entries(es2)
	if _normal_play:
		save_now("", true)
	return true


func _loot_take_all() -> void:
	if hud == null or not hud.loot_open:
		return
	var guard := 0
	while guard < 40:
		guard += 1
		var es := _loot_entries()
		if es.is_empty():
			break
		if not _loot_take(0):
			break


## v0.86 同步 2D 规范：地面掉落物弹出落地后留在原地（Pickup3D），不再自动飞向角色；走近亮金圈+「拾取 名称×N」小牌，按主键手动拾取
func _spawn_ground_pickup(kind: String, n: int, pos: Vector3, idx: int) -> void:
	if n <= 0:
		return
	var p: Node3D = Pickup3DScript.new()
	add_child(p)
	var ang := float(idx) * 2.399 + rng.randf_range(-0.35, 0.35)
	var rr := 0.34 + 0.06 * float(idx % 3) + rng.randf_range(0.0, 0.12)
	var land := Vector3(pos.x + cos(ang) * rr, 0.0, pos.z + sin(ang) * rr)
	var from := Vector3(pos.x, maxf(0.12, pos.y), pos.z)
	p.setup(kind, n, from, land)
	_ground_pickups.append(p)


func _spawn_survival_pickup(kind: String, n: int, pos: Vector3, idx: int) -> void:
	_spawn_ground_pickup(kind, n, pos, idx)


## v0.86 击杀掉落收进尸体（照 2D v0.52：roll_drops → corpse_loot，地上不再漂浮掉落物）；走近按主键开搜尸面板逐件拿
func _fill_corpse_loot(z: Zombie3D) -> void:
	if player == null or z == null or not is_instance_valid(z):
		return
	var is_brute: bool = z.get("kind") == "brute"
	# v0.86.1：不是每具尸体都有东西可搜 —— 普通丧尸 55% 有战利品（45% 空尸，走近不亮金圈、主键不变「搜尸」），大块头 100%
	if not is_brute and not survival_mode and rng.randf() >= 0.55:
		z.corpse_loot = []
		z.corpse_spilled = false
		return
	var drops: Array = []
	drops.append({"id": "cloth", "n": 2 if rng.randf() < 0.30 else 1})
	if rng.randf() < (0.90 if is_brute else 0.55):
		drops.append({"id": "parts", "n": 2 if (is_brute and rng.randf() < 0.4) else 1})
	if rng.randf() < (0.42 if is_brute else 0.17):
		drops.append({"id": "bandage", "n": 1})
	if rng.randf() < (0.32 if is_brute else 0.13):
		drops.append({"id": "food", "n": 1})
	z.corpse_loot = drops
	z.corpse_spilled = false


func _open_loot_crate(c: Node3D) -> void:
	# v0.86.2 照《明日之后》：开盖后东西留在箱子里，弹同一个竖条拾取窗口（想拿什么拿什么），不再全撒到地上
	if c == null or not is_instance_valid(c) or hud == null:
		return
	if not c.looted:
		c.open_up()
		_play_surv_sfx("crate", -3.0)
		if player != null:
			player.add_noise(float(Player3D.NOISE_GAIN["loot"]))   # v0.85 噪音：开箱翻找 +2
		var pos: Vector3 = c.global_position + Vector3(0.0, 0.65, 0.0)
		var bundles := [["bandage", 1], ["food", 1], ["cloth", 2], ["parts", 2]]
		if rng.randf() < 0.5:
			bundles.append(["bandage", 1])
		else:
			bundles.append(["parts", 1])
		var loot_list: Array = []
		for i in bundles.size():
			var bid := String(bundles[i][0])
			var bn := int(bundles[i][1])
			var merged := false
			for e2 in loot_list:
				if String(e2["id"]) == bid:
					e2["n"] = int(e2["n"]) + bn
					merged = true
					break
			if not merged:
				loot_list.append({"id": bid, "n": bn})
		c.loot = loot_list
		if player.model != null:
			player.model.reserve_ammo["ammo"] = int(player.model.reserve_ammo.get("ammo", 0)) + 32
		hud.push_pickup("弹药 +32", Color(1.0, 0.84, 0.40))
		hud.show_toast("补给箱已打开：通用弹药 +32 — 东西留在箱子里，点清单拿取")
		FX3D.burst(self, pos, Color(1.0, 0.84, 0.36), 20, 3.2, 0.045, 0.45, -8.0, Vector3(0.0, 2.2, 0.0), 75.0)
		_sv_stats["crates"] = int(_sv_stats["crates"]) + 1
	if c.loot.is_empty():
		hud.show_toast("补给箱里已经空了")
		return
	_close_other_panels()
	_loot_mode = "crate"
	_loot_corpse = null
	_loot_crate = c
	_loot_pickups.clear()
	_loot_seq = 0
	hud.open_loot(_loot_entries(), "补给箱")
	_clear_interact()


func _update_survival(delta: float) -> void:
	player.ui_menu_open = hud.bag_open or hud.attr_open or hud.station_open or hud.loot_open or hud.world_open
	_update_death(delta)
	if _normal_play:
		_update_normal_save(delta)
	if hud.bag_open and build_sys != null and build_sys.active:
		build_sys.close_build()
	# 建造系统快捷键：U 开关建造模式，F 开关附近门；建造模式下 Tab/Q 旋转边、1–5 选件、空格/Enter 确认
	if not player.demo_control and build_sys != null:
		if _bkey_just(KEY_U, "u"):
			_on_hud_action("toggle_build")
		if _bkey_just(KEY_F, "f"):
			build_sys.toggle_door_near(player.global_position)
			hud.flash_button("door_toggle", 0.28)
		if _bkey_just(KEY_E, "e"):
			if hud.station_open:
				hud.close_station()
			elif _near_station != null:
				_on_hud_action("open_station:" + String(_near_station.kind))
		if build_sys.active and not hud.bag_open:
			if _bkey_just(KEY_TAB, "tab") or _bkey_just(KEY_Q, "q"):
				_on_hud_action("build_rotate")
			if build_sys.mode == "build":
				for bki in BuildSysScript.PIECE_ORDER.size():
					if _bkey_just(KEY_1 + bki, "bk" + str(bki)):
						_on_hud_action("build_piece:" + String(BuildSysScript.PIECE_ORDER[bki]))
			if _bkey_just(KEY_SPACE, "space") or _bkey_just(KEY_ENTER, "enter"):
				_on_hud_action("build_confirm")
	if hud.bag_open or hud.attr_open or hud.loot_open or hud.world_open:
		player.touch_fire = false
		player.touch_move = Vector2.ZERO

	# 键盘快捷键：B 开关背包、G 快捷打绷带
	var b_now := Input.is_key_pressed(KEY_B)
	if b_now and not _b_key_was and not player.demo_control:
		hud.toggle_bag()
	_b_key_was = b_now
	var m_now := Input.is_key_pressed(KEY_M)
	if m_now and not _m_key_was and not player.demo_control:
		hud.toggle_world()
	_m_key_was = m_now
	var g_now := Input.is_key_pressed(KEY_G)
	# v0.76 键盘 V 开关人物属性面板
	var v_now := Input.is_key_pressed(KEY_V)
	if v_now and not _v_key_was and not player.demo_control:
		hud.toggle_attr()
	_v_key_was = v_now
	if g_now and not _g_key_was and not player.demo_control and not hud.bag_open and not hud.attr_open and not hud.loot_open:
		if player.start_heal("bandage"):
			hud.flash_button("bandage", 0.3)
	_g_key_was = g_now

	# 补给箱自动搜刮：距箱 2.15m 内停稳 → 蹲下翻找 1.3s 开盖；走动/离开/背包/治疗时停翻并回退进度
	var near_c: Node3D = null
	var best_d := 2.15
	var can_search := player.hp > 0.0 and not hud.bag_open and not hud.attr_open and not hud.loot_open and not hud.build_open and not player.is_healing()
	if can_search:
		for cr in _crates:
			if cr == null or not is_instance_valid(cr) or cr.looted:
				continue
			var d := Vector2(cr.global_position.x - player.global_position.x, cr.global_position.z - player.global_position.z).length()
			if d < best_d:
				best_d = d
				near_c = cr
	var rummaging := near_c != null and player.speed < 0.65 and not player.gathering and player._swing_t <= 0.0
	for cr in _crates:
		if cr == null or not is_instance_valid(cr) or cr.looted:
			continue
		if cr == near_c and rummaging:
			if not cr.lid_open:
				cr.open_lid()
				_play_surv_sfx("crate", -7.0)
			cr.set_search_progress(float(cr.search_p) + delta / 3.2)
		else:
			cr.set_search_progress(maxf(0.0, float(cr.search_p) - delta * (1.2 if not rummaging else 0.4)))
	if player.model != null:
		player.model.loot_active = rummaging and near_c != null and not near_c.looted
		player.model.loot_target = near_c if rummaging else null
	if rummaging and near_c != null and not near_c.lid_open:
		# 开箱前把锁扣正面（-Z 侧）转向玩家，盖子铰链在背侧、往远离玩家方向掀开，不挡手
		var to_p: Vector3 = player.global_position - near_c.global_position
		if Vector2(to_p.x, to_p.z).length() > 0.1:
			near_c.rotation.y = atan2(-to_p.x, -to_p.z)
	if near_c != null and not near_c.looted:
		player.look_at_pos(near_c.global_position)
		if rummaging:
			hud.prompt = "正在搜刮补给箱… %d%%（搜刮中）" % int(float(near_c.search_p) * 100.0)
			if float(near_c.search_p) >= 1.0:
				_open_loot_crate(near_c)
		else:
			hud.prompt = "停下站稳即可搜刮补给箱"
	_update_ground_interact()


# —— --survival 验收演示驱动：全部走真实 HUD 触控与动作回调路径 ——
func _sv_once(key: String, cond: bool) -> bool:
	if cond and not _sv_mask.has(key):
		_sv_mask[key] = true
		return true
	return false


func _run_survival(delta: float) -> void:
	_sv_t += delta
	var t := _sv_t

	if _sv_once("init", t >= 0.02):
		_sv_mask = {"init": true}
		player.demo_control = false
		player.auto_face_assist = true
		player.global_position = Vector3(0.0, 0.0, 0.0)
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.inv["bandage"] = 2
		player.inv["food"] = 1
		player.inv["cloth"] = 2
		player.inv["parts"] = 5
		player.inv_changed.emit(player.inv)
		player.model.equip_weapon("machete")
		player.model.set_gun_aim(false)
		hud.title_alpha = 0.0
		rng.seed = 20261230
		for z in get_tree().get_nodes_in_group("zombies"):
			z.queue_free()
		for r in get_tree().get_nodes_in_group("resources"):
			if (r as Node3D).global_position.distance_to(player.global_position) < 9.0:
				r.queue_free()
		_spawn_mob_ring([-12.0, 22.0], 1.65, false)
		_spawn_mob_ring([195.0], 2.0, false)
		hud.show_toast("第一阶段：击杀丧尸后走近尸体按主键搜尸（v0.86 手动拾取/搜尸）")

	if _sv_once("fire_on", t >= 0.35):
		hud._touch_down(0, hud._fire_c())
	if _sv_once("wave_extra", t >= 2.2):
		_spawn_mob_ring([150.0], 2.4, false)
	if _sv_once("fire_off", t >= 5.55):
		hud._touch_up(0)
		for z in get_tree().get_nodes_in_group("zombies"):
			if not z.dead:
				z.queue_free()
	# v0.86 搜尸验收：走到尸体旁 → 按右下主键 → 打开搜尸面板 → 点「全部拿取」→ 尸体空了自动关面板
	if _sv_once("corpse_walk", t >= 5.64):
		var corpse: Node3D = null
		for z in get_tree().get_nodes_in_group("zombies"):
			if z.dead and z.corpse_loot.size() > 0:
				corpse = z
				break
		if corpse != null:
			var dir_c: Vector3 = player.global_position - corpse.global_position
			dir_c.y = 0.0
			if dir_c.length() < 0.05:
				dir_c = Vector3(0.0, 0.0, 1.0)
			player.global_position = corpse.global_position + dir_c.normalized() * 1.05
			hud.show_toast("走到尸体旁：右下主键变成「搜尸」，按一下看尸体里有什么")
	if _sv_once("corpse_press", t >= 5.80):
		# 走近尸体按右下主键 → 打开拾取窗口，先看清丧尸尸体里有哪些东西
		hud._touch_down(11, hud._fire_c())
	if _sv_once("corpse_release", t >= 5.94):
		hud._touch_up(11)
	if _sv_once("corpse_take_one", t >= 6.02 and hud.loot_open):
		# 先点第一件（布料）逐件拿取，再看清单点「全部拾取」收尾
		var c0 := hud._loot_cell_rect(0).get_center()
		hud._touch_down(12, c0)
		hud._touch_up(12)
	if _sv_once("corpse_take_all", t >= 6.24 and hud.loot_open):
		var ar := hud._loot_all_rect().get_center()
		hud._touch_down(13, ar)
		hud._touch_up(13)

	if _sv_once("bandage_btn", t >= 6.25):
		hud._touch_down(1, hud._bandage_c())
		hud._touch_up(1)
		hud.show_toast("快捷绷带：3.0s 低头缠绕左前臂回血（移动/受击会中断）")

	# 阶段3：真实左摇杆推往补给箱（3.4, -2.8），靠近停稳后自动蹲下开盖翻找 3.2s
	if t >= 10.7 and t < 17.4:
		if hud._joy_id != 2:
			hud._touch_down(2, hud._joy_c())
		var cp: Vector3 = _crates[0].global_position
		var to_c: Vector3 = cp - player.global_position
		to_c.y = 0.0
		if to_c.length() > 0.94 and not _crates[0].looted:
			var dir2 := Vector2(to_c.x, to_c.z).normalized()
			hud._update_joy_vec(hud._joy_c() + dir2 * 50.0)
		else:
			hud._update_joy_vec(hud._joy_c())
	if _sv_once("joy_up", t >= 17.4):
		hud._touch_up(2)
	# v0.86.2 开补给箱：弹出的就是同一个竖条拾取窗口（东西留在箱子里）→ 先点第一条单独拿，再点「全部拾取」收尾
	if _sv_once("crate_take_one", t >= 17.32 and hud.loot_open and _loot_mode == "crate"):
		var rc0 := hud._loot_cell_rect(0).get_center()
		hud._touch_down(14, rc0)
		hud._touch_up(14)
	if _sv_once("crate_take_all", t >= 18.06 and hud.loot_open and _loot_mode == "crate"):
		var ar2 := hud._loot_all_rect().get_center()
		hud._touch_down(15, ar2)
		hud._touch_up(15)

	if _sv_once("bite_wave", t >= 17.6):
		_spawn_mob_ring([40.0, 220.0], 2.0, true)
		hud.show_toast("再受点伤，打开背包吃罐头（v0.83.1 背包里不能制作，制作去工作台）")
	if _sv_once("bag_open", t >= 19.2):
		for z in get_tree().get_nodes_in_group("zombies"):
			if not z.dead:
				z.queue_free()
		hud._touch_down(3, hud._bag_c())
		hud._touch_up(3)
	if _sv_once("eat_food", t >= 20.6):
		# v0.82：先点背包格位里的「罐头」，再点右侧详情的「使用」（自动收起面板开始吃 2.4s）
		var food_i := -1
		var sh_entries: Array = player.bag_entries()
		for bi in sh_entries.size():
			if String(sh_entries[bi]["id"]) == "food":
				food_i = bi
		if food_i >= 0:
			var cell_p := hud._bag_cell_rect(food_i).get_center()
			var use_p := hud._bag_detail_btn_rect(0).get_center()
			_click_bag_btn(cell_p, 5)
			_click_bag_btn(use_p, 6)
	if _sv_once("slot_sg", t >= 26.8):
		hud.trigger_ui("slot_shotgun")
		hud.show_toast("切猎枪验证：搜刮到的备弹已到账")
	if _sv_once("report", t >= 28.8):
		var ra := player.model.reserve_ammo
		print("SURVIVAL_RESULT kills=%d crates=%d bandage_heals=%d food_heals=%d crafts=%d inv=%s reserve=%s hp=%.1f" % [kills, int(_sv_stats["crates"]), int(_sv_stats["bandage_heals"]), int(_sv_stats["food_heals"]), int(_sv_stats["crafts"]), str(player.inv), str(ra), player.hp])


func _click_bag_btn(pos: Vector2, idx: int) -> void:
	hud._touch_down(idx, pos)
	hud._touch_up(idx)


func _spawn_mob_ring(angles: Array, radius: float, chase: bool) -> void:
	for a_deg in angles:
		var r := deg_to_rad(float(a_deg))
		var p: Vector3 = player.global_position + Vector3(sin(r), 0.0, -cos(r)) * radius
		spawn_zombie("walker", p, chase)


func _setup_lootclose() -> void:
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_crouch = false
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.model.equip_weapon("machete")
	player.model.set_gun_aim(false)
	hud.visible = false
	hud.title_alpha = 0.0
	for cr in _crates:
		cr.queue_free()
	_crates.clear()
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	for r in get_tree().get_nodes_in_group("resources"):
		if (r as Node3D).global_position.distance_to(player.global_position) < 8.0:
			r.queue_free()
	var c: Node3D = _spawn_crate_at(Vector3(0.0, 0.0, -0.88), 4)
	c.rotation.y = PI   # 锁扣正面朝向玩家（-Z 为箱正面，玩家站在 +Z 侧，转 PI 使正面朝 +Z）
	_lc_crate = c
	_lc_t = 0.0


var _lc_crate: Node3D = null
var _lc_mask := {}


func _lc_once(k: String, cond: bool) -> bool:
	if cond and not _lc_mask.has(k):
		_lc_mask[k] = true
		return true
	return false



func _run_lootclose_step(delta: float) -> void:
	_lc_t += delta
	var t := _lc_t
	if player.model != null:
		player.model.loot_target = _lc_crate if t < 4.85 else null
		player.model.loot_active = t >= 0.20 and t < 4.85
	if _lc_once("open_lid", t >= 0.50):
		_lc_crate.open_lid()   # 蹲下开盖后双手伸进敞开的箱子里翻找（近景展示约 4 秒翻找细节）
	if _lc_once("prep_bandage", t >= 5.45):
		player.hp = 58.0
		player.hp_changed.emit(player.hp, Player3D.MAX_HP)
		player.inv["bandage"] = 3
	if _lc_once("bandage_start", t >= 5.80):
		player.start_heal("bandage")   # 真实 3.0s 缠绕
	if _lc_once("prep_food", t >= 10.2):
		player.hp = 60.0
		player.hp_changed.emit(player.hp, Player3D.MAX_HP)
		player.inv["food"] = 2
	if _lc_once("food_start", t >= 10.55):
		player.start_heal("food")      # 真实 2.4s 吃罐头


func _run_lootclose_cam(_delta: float) -> void:
	# 前段侧前 3/4 看蹲姿与双手入箱；后段前左 3/4 近看左前臂缠绕与绷带卷
	if _lc_t < 5.15:
		cam.global_position = Vector3(1.92, 1.28, -0.42)
		cam.look_at(Vector3(0.0, 0.50, -0.60), Vector3.UP)
	else:
		cam.global_position = Vector3(-1.56, 1.56, -1.26)
		cam.look_at(Vector3(-0.03, 1.12, -0.22), Vector3.UP)
	cam.h_offset = 0.0
	cam.v_offset = 0.0


# —————————————————— 方案 B 验收：新工具武器 + 耐久 + UZI + LDoE 采集键 ——————————————————
func _setup_toolb() -> void:
	player.demo_control = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.global_position = Vector3(0.0, 0.0, -7.0)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.auto_face_assist = true
	player.hp = player.MAX_HP
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.show_toast("方案 B 验收：石斧/石镐/撬棍/工兵铲/火把 + 耐久采集键 + UZI")

	# 清理演示区（中心 0,-7 半径 18m）原有树石、麻丛、补给箱与散怪，布置专用可核对道具
	for r in get_tree().get_nodes_in_group("resources"):
		if is_instance_valid(r) and (r as Node3D).global_position.distance_to(Vector3(0, 0, -8.0)) < 18.0:
			r.queue_free()
	var keep_t := []
	for t in _trees:
		if t != null and is_instance_valid(t):
			keep_t.append(t)
	_trees.clear()
	for t in keep_t:
		_trees.append(t)
	for cr in _crates.duplicate():
		if cr != null and is_instance_valid(cr) and (cr as Node3D).global_position.distance_to(Vector3(0, 0, -8.0)) < 20.0:
			_crates.erase(cr)
			cr.queue_free()
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()

	_spawn_tree(Vector3(2.2, 0.0, -11.6), 9101, 1.0)         # 石斧演示树（固定 5 次武器命中才倒，与伤害无关）
	_spawn_rock(Vector3(4.8, 0.0, -11.6), 9201, 1.0)         # 石镐演示矿（固定 5 次武器命中才碎）
	_spawn_rock(Vector3(7.2, 0.0, -8.8), 9202, 1.0)          # 工兵铲「挖掘」演示矿
	_spawn_hemp(Vector3(-0.35, 0.0, -2.05), 9301, 1.0)        # 采麻演示麻丛 1（开阔地，无遮挡）
	_spawn_hemp(Vector3(0.95, 0.0, -2.05), 9302, 1.0)         # 采麻演示麻丛 2（并排，展示连续换丛拔采）

	var p_tree := Vector3(1.36, 0.0, -10.86)
	var p_far := Vector3(0.0, 0.0, -7.0)
	var p_rock := Vector3(3.78, 0.0, -10.58)
	var p_shov := Vector3(6.18, 0.0, -7.78)
	var p_hemp := Vector3(-0.35, 0.0, -2.85)
	var p_hemp2 := Vector3(0.95, 0.0, -2.85)
	var p_cb := Vector3(0.5, 0.0, -0.5)

	# 每段：d=时长，pos=走向目标（null 原地），slot=入场触屏点按的槽位（-1 不切），fire=按住右下主键，ev=入场特殊事件
	_tb_stages = [
		{"d": 1.1, "pos": p_far, "slot": 5, "fire": false, "ev": ""},               # 0 切石斧，未靠近树：普通攻击键（拳头）
		{"d": 1.4, "pos": p_tree, "slot": -1, "fire": false, "ev": ""},             # 1 走近树：按钮变石斧+砍伐+耐久条
		{"d": 0.9, "pos": p_tree, "slot": -1, "fire": false, "ev": ""},             # 2 静看砍伐采集键
		{"d": 7.8, "pos": p_tree, "slot": -1, "fire": true, "ev": ""},              # 3 连续砍满固定 5 刀树才倒（1/5→5/5 进度与砍痕，1.35s 慢起加速倾倒→落地扬尘→碎木飞入包）

		{"d": 1.6, "pos": p_rock, "slot": 6, "fire": false, "ev": ""},              # 4 切石镐走向矿 1：按钮变「挖矿」
		{"d": 0.9, "pos": p_rock, "slot": -1, "fire": false, "ev": ""},             # 5 展示「挖矿」标签与石镐图标
		{"d": 6.2, "pos": p_rock, "slot": -1, "fire": true, "ev": ""},              # 6 石镐固定 5 镐敲碎矿 1（5 格进度/裂纹逐镐累积）

		{"d": 1.6, "pos": p_shov, "slot": 8, "fire": false, "ev": ""},              # 7 切工兵铲走向矿 2
		{"d": 1.0, "pos": p_shov, "slot": -1, "fire": false, "ev": ""},             # 8 展示「挖掘」标签（与挖矿区分）
		{"d": 9.6, "pos": p_shov, "slot": -1, "fire": true, "ev": ""},              # 9 工兵铲固定 5 铲挖尽矿 2（1.8s 一记：踩踏板→提至胸口→右侧扬土→收回）

		{"d": 3.4, "pos": p_hemp, "slot": -1, "fire": false, "ev": "clear_z"},      # 10 清走追怪，持工兵铲走到麻丛旁：按钮标签变「采麻」
		{"d": 3.0, "pos": p_hemp, "slot": -1, "fire": true, "ev": "clear_z"},       # 11 徒手拔采第一丛麻（收起工具，双手交替伸入麻丛拔起→布料飞入包）
		{"d": 3.2, "pos": p_hemp2, "slot": -1, "fire": true, "ev": "clear_z"},      # 11b 走向并排第二丛麻继续徒手拔采（明日之后式连续采麻）
		{"d": 1.6, "pos": p_cb, "slot": 7, "fire": false, "ev": ""},               # 15 切撬棍走向交战点
		{"d": 0.8, "pos": p_cb, "slot": -1, "fire": false, "ev": "spawn_crow"},    # 16 刷 3 只丧尸，展示怪靠近时优先战斗键
		{"d": 2.8, "pos": p_cb, "slot": -1, "fire": true, "ev": ""},               # 17 撬棍 46 伤近战，锁最近单体+扣耐久
		{"d": 1.0, "pos": Vector3(0.5, 0.0, -1.2), "slot": 9, "fire": false, "ev": "spawn_torch"},  # 18 切火把+刷新火把靶怪
		{"d": 3.3, "pos": Vector3(0.5, 0.0, -1.2), "slot": -1, "fire": true, "ev": ""},             # 19 火把挥打点燃（灼烧 DoT 生效，展示约4棒）
		{"d": 1.6, "pos": Vector3(0.5, 0.0, -1.2), "slot": -1, "fire": false, "ev": ""},            # 20 停手观察持续灼烧橙字，火把耐久不再掉
		{"d": 0.8, "pos": Vector3(0.5, 0.0, -1.2), "slot": 4, "fire": false, "ev": "prep_uzi"},    # 21 切 UZI（槽位 4）
		{"d": 2.4, "pos": Vector3(0.5, 0.0, -1.2), "slot": -1, "fire": true, "ev": ""},             # 22 UZI 全自动按住右下开火连射
		{"d": 2.4, "pos": Vector3(0.5, 0.0, -1.2), "slot": -1, "fire": false, "ev": "reload"},     # 23 点换弹键：1.62s UZI 换弹动作与进度弧
		{"d": 1.2, "pos": p_cb, "slot": 7, "fire": false, "ev": "prebreak"},      # 24 切回撬棍并压残耐久到 2（红耐久条）
		{"d": 2.8, "pos": p_cb, "slot": -1, "fire": true, "ev": ""},              # 25 命中耗尽→损坏碎裂+自动切后备柴刀
		{"d": 1.7, "pos": p_cb, "slot": -1, "fire": false, "ev": "openbag"},      # 26 打开背包「工具与修理」页
		{"d": 1.3, "pos": p_cb, "slot": -1, "fire": false, "ev": "craftcrow"},    # 27 真实点击制作「撬棍」重做满耐久
		{"d": 1.8, "pos": p_cb, "slot": -1, "fire": false, "ev": "closebag"},     # 28 关闭背包：手持新做满耐久撬棍收尾
	]

func _tb_tap_slot(i: int) -> void:
	if hud == null:
		return
	var k: String = String(Player3D.TOOLBAR_KINDS[clampi(i, 0, Player3D.TOOLBAR_KINDS.size() - 1)])
	# v0.83.2：底部主/副武器两格已去掉——目标武器在另一槽时真实点右侧「切换」圆键；就在当前槽但手里不是它时经 UI 动作重新掏出
	var si := -1
	if player != null:
		if String(player.wep_slots[0]) == k:
			si = 0
		elif String(player.wep_slots[1]) == k:
			si = 1
	if si >= 0:
		if player != null and player.wep_slot != si:
			var c := hud._switch_btn_c()
			hud._touch_down(60 + i, c)
			hud._touch_up(60 + i)
		elif player == null or player.model == null or String(player.model.weapon_kind) != k:
			hud.trigger_ui("equip_slot:%d" % si)
	else:
		hud.trigger_ui("slot_" + k)

func _tb_press_fire(on: bool) -> void:
	if hud == null:
		return
	var want := on and not hud.bag_open
	if want and not hud.fire_held:
		hud._touch_down(77, hud._fire_c())
	elif not want and hud.fire_held:
		hud._touch_up(77)

func _tb_spawn_targets(specs: Array, hp_val: float) -> void:
	for off in specs:
		var z := spawn_zombie("walker", player.global_position + Vector3(off.x, 0.0, off.y), true)
		if z != null:
			z.force_chase = true
			z.max_hp = hp_val
			z.hp = hp_val
			z.dmg = 1.5

func _tb_clear_zombies() -> void:
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z):
			z.queue_free()

func _run_toolb(delta: float) -> void:
	if not has_meta("tb_init"):
		set_meta("tb_init", true)
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("--tbstart="):
				_tb_t = float(String(a).substr(10))
				var acc := 0.0
				var last_slot := 0
				for st0 in _tb_stages:
					if int(st0.get("slot", -1)) >= 0:
						last_slot = int(st0["slot"])
					acc += float(st0["d"])
					if _tb_t <= acc:
						player.model.equip_weapon(Player3D.TOOLBAR_KINDS[last_slot])
						var jp: Vector3 = st0.get("pos", player.global_position)
						player.global_position = Vector3(jp.x, 0.0, jp.z)
						break
	_tb_t += delta
	var total_t := 0.0
	for st in _tb_stages:
		total_t += float(st["d"])

	# 推进到当前时间所在分镜
	var acc := 0.0
	var idx := _tb_stages.size() - 1
	for i in _tb_stages.size():
		acc += float(_tb_stages[i]["d"])
		if _tb_t <= acc:
			idx = i
			break

	if _tb_t >= total_t:
		_tb_press_fire(false)
		hud.move_vec = Vector2.ZERO
		if not _tb_done:
			_tb_done = true
			var uzi_spent := _tb_uzi_fired
			print("TOOLB_RESULT inv_wood=%d inv_stone=%d inv_cloth=%d broken_crowbar=%s tools_crafted=%d repairs=%d burns=%d melee_hits=%d res_hits=%d broken_cnt=%d uzi_shots_est=%d hp=%.1f cur_wep=%s cur_dur=%.1f" % [
				int(player.inv.get("wood", 0)), int(player.inv.get("stone", 0)), int(player.inv.get("cloth", 0)),
				str(player.is_weapon_broken("crowbar")), int(player.stats_b["tools_crafted"]), int(player.stats_b["repairs"]),
				int(player.stats_b["burns_applied"]), int(player.stats_b["melee_hits"]), int(player.stats_b["res_hits"]),
				int(player.stats_b["broken"]), uzi_spent, player.hp, player.model.weapon_kind, player.weapon_cur_dur()])
		return

	var st: Dictionary = _tb_stages[idx]
	if _tb_stage != idx:
		_tb_stage = idx
		if int(st.get("slot", -1)) >= 0:
			_tb_tap_slot(int(st["slot"]))
		_tb_press_fire(false)
		# 每段开始把演示主角生命回满（展示自然受击反馈但不中途倒地）
		player.hp = player.MAX_HP
		player.hp_changed.emit(player.hp, player.MAX_HP)
		match String(st.get("ev", "")):
			"clear_z":
				_tb_clear_zombies()
			"spawn_crow":
				_tb_spawn_targets([Vector2(1.8, -1.6), Vector2(-1.9, -1.5), Vector2(0.4, -2.4)], 80.0)
			"spawn_torch":
				_tb_clear_zombies()
				_tb_spawn_targets([Vector2(1.1, -1.7), Vector2(-1.0, -1.9)], 150.0)
			"prep_uzi":
				_tb_clear_zombies()
				_tb_uzi_shot_start = player.model.get_mag_ammo("uzi")
				_tb_spawn_targets([Vector2(1.4, -7.5), Vector2(-1.6, -8.2), Vector2(2.6, -9.0), Vector2(-2.8, -9.5)], 60.0)
			"reload":
				_tb_uzi_mag_after_fire = player.model.get_mag_ammo("uzi")
				_tb_uzi_fired = _tb_uzi_shot_start - _tb_uzi_mag_after_fire
				hud.trigger_ui("reload")
			"prebreak":
				_tb_clear_zombies()
				player.debug_set_dur("crowbar", 2.0)
				hud.show_toast("演示：将撬棍耐久压至 2 点，测试耗尽损坏")
				_tb_spawn_targets([Vector2(1.4, -1.3), Vector2(-1.3, -1.2)], 95.0)
			"openbag":
				player.add_item("parts", 8)
				hud.open_bag()
			"craftcrow":
				# v0.83.1 背包里不能制作：撬棍走工作台同源的配方制作动作（craft: 路由 -> player.craft_recipe）
				hud.trigger_ui("craft:tool_crowbar")
				print("TOOLB_CRAFT_CLICK broken_after=", player.is_weapon_broken("crowbar"), " dur=", player.weapon_cur_dur("crowbar"), " cur_wep=", player.model.weapon_kind)
			"closebag":
				var cc := hud._bag_close_rect().get_center()
				hud._touch_down(52, cc)
				hud._touch_up(52)
	elif _tb_t >= 0.0:
		# 持续按住主攻击键状态同步（背包打开时自动松开）
		_tb_press_fire(bool(st.get("fire", false)))

	# 摇杆输入：平滑按比例走向目标点（幅值 <0.86 保持走而非冲刺）
	var goal: Vector3 = st.get("pos", player.global_position)
	var d := goal - player.global_position
	d.y = 0.0
	if d.length() < 0.14 or hud.bag_open or player.gathering:
		hud.move_vec = Vector2.ZERO
	else:
		var mag := clampf(d.length() * 0.85, 0.24, 0.62)
		hud.move_vec = Vector2(d.x, d.z).normalized() * mag

# —— 近景握持与刃口检查（--toolclose）：6 把新装备逐一自动切出并保存 PNG 到 /tmp/toolclose_*.png ——
func _setup_toolclose() -> void:
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.global_position = Vector3(0.0, 0.0, 20.0)
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.model.set_gun_aim(false)
	# 清掉周围丧尸以免近景干扰
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z) and (z as Node3D).global_position.distance_to(player.global_position) < 20.0:
			z.queue_free()

func _run_toolclose_step(delta: float) -> void:
	if "--choponly" in OS.get_cmdline_user_args() and _tc_t < 1.0:
		_tc_t = 13.2
	_tc_t += delta
	var order := ["stone_axe", "stone_pickaxe", "crowbar", "shovel", "torch", "uzi"]
	if _tc_t < 13.2:
		var idx := mini(int(_tc_t / 2.2), order.size() - 1)
		if idx != _tc_idx:
			_tc_idx = idx
			player.model.equip_weapon(order[idx])
		player.model.rotation.y = sin(_tc_t * 2.0) * 0.12
		var local_t := fmod(_tc_t, 2.2)
		for mark_i in 2:
			var key := "shot_%d_%d" % [idx, mark_i]
			var mt := 0.95 if mark_i == 0 else 1.95
			if local_t >= mt and not has_meta(key):
				set_meta(key, true)
				_tc_save("/tmp/toolclose_%s_%d.png" % [order[idx], mark_i])
	else:
		if _tc_t < 22.2:
			# 13.2s 起：石斧/石镐/工兵铲各打一记完整砍柴动作，抓「蓄力顶 / 命中劈入」两帧核对刃口朝向
			var corder := ["stone_axe", "stone_pickaxe", "shovel"]
			var ct := _tc_t - 13.2
			var ci := mini(int(ct / 3.0), corder.size() - 1)
			if _tc_idx != 100 + ci:
				_tc_idx = 100 + ci
				player.model.equip_weapon(corder[ci])
				player.model.chop_loop = true
				player.model.play_attack(0.95, "chop")
			var frac := player.model.attack_t / 0.95
			if frac <= 0.62 and not has_meta("craise_%d" % ci):
				set_meta("craise_%d" % ci, true)
				_tc_save("/tmp/chop_%s_raise.png" % corder[ci])
			if frac <= 0.22 and not has_meta("chit_%d" % ci):
				set_meta("chit_%d" % ci, true)
				_tc_save("/tmp/chop_%s_hit.png" % corder[ci])
		else:
			# 22.2s 起：UZI 托握 + 全自动点射 + 1.62s 换弹特写
			var tu := _tc_t - 22.2
			if _tc_idx != 999:
				_tc_idx = 999
				player.model.chop_loop = false
				player.model.equip_weapon("uzi")
				player.model.set_gun_aim(false)
			player.model.rotation.y = sin(tu * 1.5) * 0.10
			if tu >= 0.8 and tu < 1.8 and not player.model.is_reloading():
				if not has_meta("uzi_fire_cd") or _tc_t >= float(get_meta("uzi_fire_cd")):
					if player.model.fire_gun():
						set_meta("uzi_fire_cd", _tc_t + 0.12)
			if tu >= 2.4 and not has_meta("uzi_rel_done"):
				set_meta("uzi_rel_done", true)
				player.model.start_reload()

func _tc_save(out_p: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out_p)
		print("TOOLCLOSE_SAVED ", out_p)

func _run_toolclose_cam(_delta: float) -> void:
	if _tc_t >= 22.2:
		var cu := player.global_position
		var wu: Vector3 = player.model.weapon.global_position
		cam.global_position = cu + Vector3(1.05, 1.46, -1.48)
		cam.look_at(wu.lerp(cu + Vector3(0.05, 1.15, -0.15), 0.35), Vector3.UP)
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		return
	if _tc_t >= 13.2:
		var cc := player.global_position
		cam.global_position = cc + Vector3(1.55, 1.72, -2.35)
		cam.look_at(cc + Vector3(0.0, 1.05, -0.45), Vector3.UP)
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		return
	var wpos: Vector3 = player.model.weapon.global_position if player.model != null else (player.global_position + Vector3(0.3, 1.1, -0.4))
	var c := player.global_position
	var idx := maxi(0, _tc_idx)
	# 前 1.1s 正前右 3/4，后 1.1s 右侧微俯，兼顾检查握点贴合与刃口/枪口朝向
	if fmod(_tc_t, 2.2) < 1.1:
		cam.global_position = c + Vector3(1.05, 1.52, -1.55)
		cam.look_at(wpos.lerp(c + Vector3(0.05, 1.12, -0.2), 0.35), Vector3.UP)
	else:
		cam.global_position = c + Vector3(1.85, 1.32, -0.35)
		cam.look_at(wpos.lerp(c + Vector3(0.0, 1.12, -0.2), 0.30), Vector3.UP)
	cam.h_offset = 0.0
	cam.v_offset = 0.0


# —————————————————— v0.56 建造系统：键盘辅助 / 正式俯视角演示 / 无头测试 ——————————————————

func _bkey_just(code: int, tag: String) -> bool:
	var now := Input.is_key_pressed(code)
	var was := bool(_bkey_prev.get(tag, false))
	_bkey_prev[tag] = now
	return now and not was


func _bd_once(id: int, cond: bool) -> bool:
	if cond and not _bd_done.has(id):
		_bd_done[id] = true
		return true
	return false


func _bd_clear_area(center: Vector3, rad: float) -> void:
	for z in get_tree().get_nodes_in_group("zombies"):
		if z != null and is_instance_valid(z):
			z.dead = true
			z.player = null
			z.queue_free()
	for r in get_tree().get_nodes_in_group("resources"):
		if r != null and is_instance_valid(r):
			var d := Vector2(r.global_position.x - center.x, r.global_position.z - center.z).length()
			if d < rad:
				var rb = r.get("_body")
				if rb != null and is_instance_valid(rb):
					rb.collision_layer = 0
					for ch in rb.get_children():
						if ch is CollisionShape3D:
							(ch as CollisionShape3D).disabled = true
				r.queue_free()
	_trees.clear()
	for cr in _crates.duplicate():
		if cr != null and is_instance_valid(cr):
			var dc := Vector2(cr.global_position.x - center.x, cr.global_position.z - center.z).length()
			if dc < rad + 4.0:
				_crates.erase(cr)
				cr.queue_free()


func _bd_most_damaged() -> Node:
	var best: Node = null
	var worst := 0.999
	if build_sys == null:
		return null
	for k in build_sys.pieces.keys():
		var p: Node = build_sys.pieces[k]
		if p == null or not is_instance_valid(p) or p.destroyed or p.piece_kind == "floor":
			continue
		var r: float = p.hp / maxf(p.max_hp, 1.0)
		if r < worst:
			worst = r
			best = p
	return best


func _bd_walk_to(target: Vector3) -> bool:
	var p: Vector3 = player.global_position
	var d := Vector3(target.x - p.x, 0.0, target.z - p.z)
	player.demo_run = false
	if d.length() < 0.12:
		player.demo_move = Vector3.ZERO
		return true
	player.demo_move = d.normalized() * clampf(d.length() / 0.35, 0.30, 1.0)
	return false


func _bd_build(kind: String, pt: Vector3) -> void:
	_on_hud_action("build_piece:" + kind)
	build_sys.set_preview_at(pt)
	_on_hud_action("build_confirm")


func _run_builddemo(delta: float) -> void:
	_bd_t += delta
	var t := _bd_t
	var base_c := Vector3(13.0, 0.0, 14.0)
	if _bd_once(0, t >= 0.02):
		_bd_clear_area(base_c, 16.0)
		player.global_position = Vector3(13.0, 0.0, 14.4)
		player.velocity = Vector3.ZERO
		player.yaw = PI
		player.rotation.y = PI
		player.demo_move = Vector3.ZERO
		player.add_item("wood", 260 - int(player.inv.get("wood", 0)))
		player.add_item("stone", 90 - int(player.inv.get("stone", 0)))
		player.add_item("parts", 45 - int(player.inv.get("parts", 0)))
		player.add_item("cloth", 20 - int(player.inv.get("cloth", 0)))
		player.model.equip_weapon("machete")
		hud.title_alpha = 0.0

	# 1) 打开建造模式（锤子图标圆钮 → 底部四模式面板出现）
	if _bd_once(1, t >= 0.6):
		_on_hud_action("toggle_build")
		hud.show_toast("建造模式（LDoE 锤子四模式 × 明日之后网格吸附）")

	# 2) 铺木地板：屋内 6 格 + 前院 1 格
	var floors := [Vector3(11, 0, 13), Vector3(13, 0, 13), Vector3(15, 0, 13), Vector3(11, 0, 15), Vector3(13, 0, 15), Vector3(15, 0, 15), Vector3(15, 0, 17)]
	for i in floors.size():
		if _bd_once(100 + i, t >= 1.1 + float(i) * 0.42):
			_bd_build("floor", floors[i])
			if i + 1 < floors.size():
				build_sys.set_preview_at(floors[i + 1])
			elif i + 1 == floors.size():
				build_sys.set_preview_at(Vector3(11, 0, 12))

	# 3) 围木墙、装木门与窗墙、门口西侧布地刺陷阱
	var builds := [
		[4.4, "wall", Vector3(11, 0, 12)],
		[4.85, "wall", Vector3(13, 0, 12)],
		[5.3, "wall", Vector3(15, 0, 12)],
		[5.75, "wall", Vector3(10, 0, 13)],
		[6.2, "wall", Vector3(10, 0, 15)],
		[6.65, "wall", Vector3(11, 0, 16)],
		[7.1, "door", Vector3(13, 0, 16)],
		[7.55, "wall", Vector3(15, 0, 16)],
		[8.0, "wall", Vector3(16, 0, 13)],
		[8.45, "window", Vector3(16, 0, 15)],
		[8.95, "spike", Vector3(9, 0, 13)],
		[9.45, "spike", Vector3(9, 0, 15)],
	]
	for i in builds.size():
		if _bd_once(200 + i, t >= float(builds[i][0])):
			_bd_build(String(builds[i][1]), builds[i][2])
			if i + 1 < builds.size():
				build_sys.set_preview_at(builds[i + 1][2])

	# 幽灵重叠变红提示演示一下，再退回正常
	if _bd_once(3, t >= 9.9):
		_on_hud_action("build_piece:wall")
		build_sys.set_preview_at(Vector3(11, 0, 12))

	# 4) 开关门演示：切出建造模式 → 点「开门」→ 真人穿过门洞走出 → 走回屋内 → 关门
	if _bd_once(4, t >= 10.6):
		_on_hud_action("toggle_build")
	if _bd_once(5, t >= 11.0):
		_on_hud_action("door_toggle")
		hud.flash_button("door_toggle", 0.4)
	if t >= 11.4 and t < 12.9:
		_bd_walk_to(Vector3(13.0, 0.0, 17.35))
	elif t >= 12.9 and t < 13.1:
		player.demo_move = Vector3.ZERO
	if t >= 13.1 and t < 14.4:
		_bd_walk_to(Vector3(13.0, 0.0, 14.35))
	elif t >= 14.4 and t < 14.6:
		player.demo_move = Vector3.ZERO
	if _bd_once(6, t >= 14.5):
		player.demo_move = Vector3.ZERO
		_on_hud_action("door_toggle")
		hud.flash_button("door_toggle", 0.4)
		player.yaw = PI

	# 5) 升级模式：北中木墙 → 石墙 → 铁墙，西侧木墙升石墙，木门升加固铁门
	if _bd_once(7, t >= 15.0):
		_on_hud_action("toggle_build")
	if _bd_once(8, t >= 15.3):
		_on_hud_action("build_mode:upgrade")
	if _bd_once(9, t >= 16.0):
		build_sys.set_preview_at(Vector3(13.0, 0.0, 12.0))
	if _bd_once(10, t >= 16.5):
		build_sys.set_preview_at(Vector3(13.0, 0.0, 12.0))
		_on_hud_action("build_confirm")
	if _bd_once(11, t >= 18.0):
		build_sys.set_preview_at(Vector3(13.0, 0.0, 12.0))
		_on_hud_action("build_confirm")
	if _bd_once(12, t >= 19.2):
		build_sys.set_preview_at(Vector3(10.0, 0.0, 13.0))
		_on_hud_action("build_confirm")
	if _bd_once(13, t >= 20.4):
		build_sys.set_preview_at(Vector3(13.0, 0.0, 16.0))
		_on_hud_action("build_confirm")

	# 6) 丧尸冲家：西侧两只踩地刺减速掉血再啃西墙，南侧咬加固门与南墙，北侧冲撞者啃木墙
	if _bd_once(14, t >= 21.6):
		_on_hud_action("toggle_build")
		player.yaw = PI
		player.global_position = Vector3(13.0, 0.0, 14.2)
		player.demo_move = Vector3.ZERO
	if _bd_once(15, t >= 21.9):
		var spawns := [
			["walker", Vector3(7.5, 0, 13.0)],
			["walker", Vector3(7.3, 0, 14.8)],
			["walker", Vector3(13.4, 0, 18.2)],
			["brute", Vector3(11.0, 0, 17.8)],
		]
		for s in spawns:
			var z := spawn_zombie(String(s[0]), s[1], true)
			if z != null:
				z.aggro_range = 30.0
	if t >= 22.2 and t < 26.0:
		# 主角在屋内持柴刀戒备转向威胁方向（不出屋）
		player.demo_move = Vector3.ZERO

	# 7) 修理模式：修理被冲撞者啃掉的北东木墙（修理前先看一眼残血血条）
	if _bd_once(16, t >= 26.2):
		_on_hud_action("toggle_build")
	if _bd_once(17, t >= 26.4):
		_on_hud_action("build_mode:repair")
	if _bd_once(18, t >= 26.7):
		var dm: Node = _bd_most_damaged()
		if dm != null:
			build_sys.set_preview_at(dm.global_position)
	if _bd_once(19, t >= 27.8):
		var dm2: Node = _bd_most_damaged()
		if dm2 != null:
			build_sys.set_preview_at(dm2.global_position)
		_on_hud_action("build_confirm")

	# 8) 拆除模式：拆前院木地板返还 50% 材料
	if _bd_once(20, t >= 28.8):
		_on_hud_action("build_mode:demolish")
	if _bd_once(21, t >= 29.0):
		build_sys.set_preview_at(Vector3(15.0, 0.0, 17.0))
	if _bd_once(22, t >= 30.0):
		_on_hud_action("build_confirm")

	# 9) 退出建造回到常规视角，看完好铁墙/石墙/铁门 + 门前尸群继续扑咬到片尾
	if _bd_once(23, t >= 31.2):
		_on_hud_action("toggle_build")
		hud.show_toast("家园防线成型：铁墙 1800 HP · 石墙 800 HP · 铁门 700 HP")
	if t >= 31.2 and t < 35.2:
		player.demo_move = Vector3.ZERO


# —————————————————— 无头自动化测试（-- --build --fixed-fps 30） ——————————————————

func _run_build_test() -> void:
	for i in 4:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	var bs: Node = build_sys
	bs.demo_control_build = true
	_bd_clear_area(Vector3(13.0, 0.0, 15.0), 24.0)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# 初始库存给定量便于精确核对扣料与返还
	player.add_item("wood", 200 - int(player.inv.get("wood", 0)))
	player.add_item("stone", 100 - int(player.inv.get("stone", 0)))
	player.add_item("parts", 50 - int(player.inv.get("parts", 0)))
	player.add_item("cloth", 30 - int(player.inv.get("cloth", 0)))

	# 1) 打开建造模式：解锁移动只锁攻击
	bs.open_build()
	(check as Callable).call("open_ui", hud.build_open and player.build_mode and not player.ui_menu_open)
	player.demo_control = false
	player.global_position = Vector3(13.0, 0.0, 26.0)
	player.velocity = Vector3.ZERO
	var mx0: float = player.global_position.x
	hud.move_vec = Vector2(0.7, 0.0)
	for i in 25:
		await get_tree().physics_frame
	hud.move_vec = Vector2.ZERO
	(check as Callable).call("move_in_build", player.global_position.x - mx0 > 0.4)

	# 2) 木地板建造扣料 + 同格去重
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.global_position = Vector3(13.0, 0.0, 15.2)
	var w0 := int(player.inv.get("wood", 0))
	var f_ok: bool = bs.do_build("floor", Vector3(13.0, 0.0, 15.0))
	var w1 := int(player.inv.get("wood", 0))
	var dup_ok: bool = bs.do_build("floor", Vector3(13.2, 0.0, 14.9))
	(check as Callable).call("floor_cost6", f_ok and w1 == w0 - 6 and not dup_ok and int(player.inv.get("wood", 0)) == w1)

	# 3) 触屏点击建造件卡与模式标签走真实 HUD 命中链路
	hud.build_open = true
	var hit_card: bool = hud._touch_down(-9, hud._build_card_rect(1).get_center())
	(check as Callable).call("hud_card_select", hit_card and hud.build_piece == "wall" and bs.cur_piece == "wall")

	# 4) 材料不足拒绝且不扣料
	player.add_item("wood", 3 - int(player.inv.get("wood", 0)))
	var poor_ok: bool = bs.do_build("wall", Vector3(11.0, 0.0, 12.0))
	(check as Callable).call("no_mat_reject", not poor_ok and int(player.inv.get("wood", 0)) == 3 and not bs.pieces.has("e:h:5,12"))
	player.add_item("wood", 200 - int(player.inv.get("wood", 0)))

	# 5) 搭 1×1 封闭小屋（北墙、西墙、东窗墙、南木门）
	bs.select_piece("wall")
	var b_n: bool = bs.do_build("wall", Vector3(13.0, 0.0, 14.0))
	var b_w: bool = bs.do_build("wall", Vector3(12.0, 0.0, 15.0))
	var b_e: bool = bs.do_build("window", Vector3(14.0, 0.0, 15.0))
	var b_d: bool = bs.do_build("door", Vector3(13.0, 0.0, 16.0))
	(check as Callable).call("cabin_built", b_n and b_w and b_e and b_d and bs.pieces.size() == 5)
	var door_p: Node = bs.pieces.get("e:h:6,8", null)
	(check as Callable).call("door_found", door_p != null)

	# 6) 关门挡人：非演示输入往南推 1.5s 过不去
	player.demo_control = false
	player.global_position = Vector3(13.0, 0.0, 14.7)
	player.velocity = Vector3.ZERO
	hud.move_vec = Vector2(0.0, 0.75)
	for i in 45:
		await get_tree().physics_frame
	hud.move_vec = Vector2.ZERO
	(check as Callable).call("closed_door_blocks", player.global_position.z > 15.30 and player.global_position.z < 15.78)

	# 7) 点屏幕「开门」圆钮开门 → 穿门而出
	var hit_dbtn: bool = hud._touch_down(-9, hud._door_btn_c())
	await get_tree().physics_frame
	for i in 12:
		await get_tree().physics_frame
	(check as Callable).call("door_open_btn", hit_dbtn and door_p != null and door_p.is_open)
	player.global_position = Vector3(13.0, 0.0, 14.8)
	player.velocity = Vector3.ZERO
	hud.move_vec = Vector2(0.0, 0.75)
	for i in 60:
		await get_tree().physics_frame
	hud.move_vec = Vector2.ZERO
	(check as Callable).call("walk_through_open", player.global_position.z > 16.8)

	# 8) 关门回屋再测关上后仍挡人
	player.global_position = Vector3(13.0, 0.0, 14.8)
	player.velocity = Vector3.ZERO
	bs.toggle_door_near(player.global_position)
	for i in 40:
		await get_tree().physics_frame
	(check as Callable).call("door_closed_again", door_p != null and not door_p.is_open)
	hud.move_vec = Vector2(0.0, 0.75)
	for i in 40:
		await get_tree().physics_frame
	hud.move_vec = Vector2.ZERO
	(check as Callable).call("reclosed_blocks", player.global_position.z > 15.30 and player.global_position.z < 15.78)
	player.demo_control = true
	player.demo_move = Vector3.ZERO

	# 9) 丧尸贴门挠门不掉玩家血（玩家就站门内侧 1.2m 处）
	player.global_position = Vector3(13.0, 0.0, 15.3)
	player.velocity = Vector3.ZERO
	var zd: Node = spawn_zombie("walker", Vector3(13.0, 0.0, 17.5), true)
	zd.aggro_range = 30.0
	var door_hp0: float = door_p.hp if door_p != null else 0.0
	for i in 220:
		await get_tree().physics_frame
	var door_dmg_ok: bool = door_p != null and door_p.hp < door_hp0 - 20.0 and int(bs.stats()["wall_dmg_events"]) >= 2
	(check as Callable).call("zombie_gnaws_door", door_dmg_ok and player.hp >= 99.5)
	if is_instance_valid(zd):
		zd.queue_free()
	await get_tree().physics_frame

	# 10) 地刺陷阱：丧尸贴西墙站在地刺上被扎掉血 + 减速 + 耗耐久
	var sp_ok: bool = bs.do_build("spike", Vector3(11.0, 0.0, 15.0))
	var sp_p: Node = bs.pieces.get("s:5,7", null)
	var zs: Node = spawn_zombie("walker", Vector3(11.0, 0.0, 15.0), true)
	zs.aggro_range = 30.0
	var sp_hp0: float = sp_p.hp if sp_p != null else 0.0
	var zs_hp0: float = zs.hp
	var slow_seen := false
	for i in 110:
		await get_tree().physics_frame
		if is_instance_valid(zs) and zs.spike_slow_t > 0.0:
			slow_seen = true
	var sp_lost: float = (zs_hp0 - zs.hp) if is_instance_valid(zs) else 999.0
	(check as Callable).call("spike_damage_slow", sp_ok and sp_lost >= 30.0 and slow_seen and sp_p != null and sp_p.hp < sp_hp0)
	if is_instance_valid(zs):
		zs.queue_free()
	await get_tree().physics_frame

	# 11) 升级链：木墙→石墙(HP 800)→铁墙(HP 1800)→满级拒升；门升加固铁门(HP 700)
	var wn: Node = bs.pieces.get("e:h:6,7", null)
	var st0 := int(player.inv.get("stone", 0))
	var up1: bool = bs.do_upgrade(wn) if wn != null else false
	var st1 := int(player.inv.get("stone", 0))
	var up2: bool = bs.do_upgrade(wn) if wn != null else false
	var up3: bool = bs.do_upgrade(wn) if wn != null else false
	(check as Callable).call("upgrade_chain", up1 and up2 and not up3 and wn != null and wn.tier == 3 and wn.max_hp == 1800.0 and st0 - st1 == 10)
	# 12) 修理：受损门回满、满血拒修（在门升阶回满之前测）
	var w_before_rep := int(player.inv.get("wood", 0))
	var rep_ok: bool = bs.do_repair(door_p) if door_p != null else false
	var rep_again: bool = bs.do_repair(door_p) if door_p != null else false
	(check as Callable).call("repair", rep_ok and not rep_again and door_p != null and door_p.hp == door_p.max_hp and int(player.inv.get("wood", 0)) == w_before_rep - 2)

	var up_d: bool = bs.do_upgrade(door_p) if door_p != null else false
	(check as Callable).call("door_upgrade", up_d and door_p != null and door_p.tier == 2 and door_p.max_hp == 700.0)

	# 13) 拆除返还 50%：窗墙基础木×7 → 还木×3
	var cnt_before: int = bs.pieces.size()
	var win_p: Node = bs.pieces.get("e:v:7,7", null)
	var wb_before := int(player.inv.get("wood", 0))
	var dem_ok: bool = bs.do_demolish(win_p) if win_p != null else false
	(check as Callable).call("demolish_refund", dem_ok and win_p != null and win_p.is_queued_for_deletion() and bs.pieces.size() == cnt_before - 1 and int(player.inv.get("wood", 0)) == wb_before + 3)

	# 14) 退出建造恢复攻击权限
	bs.close_build()
	(check as Callable).call("close_restore", not hud.build_open and not player.build_mode)

	bs.close_build()
	print("BUILD_RESULT pass=%d fail=%d spike_lost=%.0f stats=%s items=%s" % [int(cnts["pass"]), int(cnts["fail"]), sp_lost, JSON.stringify(bs.stats()), ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


# —————————————————— v0.57 丧尸命中爆浆 / 断肢 / 飞头 / 贯穿躯干：无头测试（--gore）——————————————————

func _run_gore_test() -> void:
	for i in 4:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	_bd_clear_area(Vector3(0.0, 0.0, 2.0), 30.0)
	await get_tree().physics_frame
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(0.0, 0.0, 8.0)
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.model.equip_weapon("machete")
	player.model.set_gun_aim(false)
	await get_tree().physics_frame

	# 1) 柴刀 L 横扫（非致死）→ 削断一条胳膊：丧尸活着、对应 arm 节点隐藏、飞出断臂 gib
	var a := spawn_zombie("walker", Vector3(0.0, 0.0, 5.5), false)
	a.player = null
	a.aggro_range = 0.0
	a.max_hp = 400.0
	a.hp = 400.0
	a._bar.visible = false
	await get_tree().physics_frame
	a.take_damage(34.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "machete", "slash": "L"})
	var arm_gone: bool = a._gore_arm_l_gone or a._gore_arm_r_gone
	var arm_hidden: bool = (not a.model.arm_l.visible) or (not a.model.arm_r.visible)
	(check as Callable).call("sweep_sever_arm", arm_gone and arm_hidden and not a.dead and a.hp > 0.0 and get_tree().get_nodes_in_group("gore_gibs").size() >= 1)

	# 2) 断臂丧尸还能继续追打（不出错）：跑 90 帧等断臂肉块落地并弹停
	a.player = null
	for i in 90:
		await get_tree().physics_frame
	var gibs := get_tree().get_nodes_in_group("gore_gibs")
	var landed := 0
	for g in gibs:
		if g is GoreGib3D and (g as GoreGib3D).rest:
			landed += 1
	(check as Callable).call("gib_lands_rests", gibs.size() >= 1 and landed >= 1)
	# 断臂后同一只丧尸再吃 R 反斜劈致死 → 斩首飞头
	a.take_damage(400.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "machete", "slash": "R"})
	(check as Callable).call("followup_decap", a.dead and a._gore_head_gone and not a.model.head.visible)

	# 3) 柴刀 V 竖劈致死 → 飞头 + 断口 + 血泊
	var blood0: int = get_tree().get_nodes_in_group("gore_blood").size()
	var b := spawn_zombie("walker", Vector3(1.8, 0.0, 5.4), false)
	b.player = null
	b.aggro_range = 0.0
	b.max_hp = 100.0
	b.hp = 20.0
	b._bar.visible = false
	await get_tree().physics_frame
	b.take_damage(34.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "machete", "slash": "V"})
	(check as Callable).call("slash_decap", b.dead and b._gore_head_gone and not b.model.head.visible)
	(check as Callable).call("blood_pool_spawned", get_tree().get_nodes_in_group("gore_blood").size() > blood0)

	# 4) 子弹爆头：非致死 = 头部贯穿血洞（头还在、丧尸活着）；致死 = 爆头飞头 + 碎骨/脑浆块
	var c0 := spawn_zombie("walker", Vector3(-0.9, 0.0, 5.4), false)
	c0.player = null
	c0.aggro_range = 0.0
	c0._bar.visible = false
	await get_tree().physics_frame
	var hc0: int = c0.model.head.get_child_count()
	c0.take_damage(20.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "pistol", "zone": "head", "ray_dir": Vector3(0.0, 0.0, -1.0)})
	(check as Callable).call("headshot_wound_alive", not c0.dead and not c0._gore_head_gone and c0.model.head.visible and c0.model.head.get_child_count() > hc0 and c0.hp < 100.0)
	var c := spawn_zombie("walker", Vector3(-2.2, 0.0, 5.4), false)
	c.player = null
	c.aggro_range = 0.0
	c.max_hp = 100.0
	c.hp = 18.0
	c._bar.visible = false
	await get_tree().physics_frame
	var gibs_before: int = get_tree().get_nodes_in_group("gore_gibs").size()
	c.take_damage(20.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "pistol", "zone": "head", "ray_dir": Vector3(0.0, 0.0, -1.0), "point": c.global_position + Vector3(0.0, 1.5, 0.15)})
	(check as Callable).call("pistol_headshot_kill", c._gore_head_gone and c.dead and not c.model.head.visible)
	(check as Callable).call("headshot_chunks", get_tree().get_nodes_in_group("gore_gibs").size() >= gibs_before + 3)

	# 5) 子弹贯穿躯干（非致死）：入口+出口洞，_gore_torso_holes 累加，丧尸还活着
	var d := spawn_zombie("walker", Vector3(0.0, 0.0, 3.2), false)
	d.player = null
	d.aggro_range = 0.0
	d.max_hp = 400.0
	d.hp = 400.0
	d._bar.visible = false
	await get_tree().physics_frame
	d.take_damage(28.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "rifle", "zone": "torso", "ray_dir": Vector3(0.0, 0.0, -1.0)})
	(check as Callable).call("torso_pierce_hole", d._gore_torso_holes == 1 and not d.dead and d.hp < 400.0)
	d.take_damage(28.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "rifle", "zone": "torso", "ray_dir": Vector3(0.0, 0.0, -1.0)})
	(check as Callable).call("torso_pierce_stack", d._gore_torso_holes == 2 and not d.dead)

	# 6) 命中分区（几何）：对准头部的高弹道 = head；胸口高度 = torso
	var zc := spawn_zombie("walker", Vector3(3.2, 0.0, 3.2), false)
	zc.player = null
	zc.aggro_range = 0.0
	zc.yaw = PI
	zc.rotation.y = PI
	zc.facing = Vector3(0.0, 0.0, 1.0)
	await get_tree().physics_frame
	var head_w: Vector3 = zc.model.head.to_global(Vector3(0.0, 0.12, 0.0))
	var from_h: Vector3 = head_w + Vector3(0.0, 0.0, 4.0)
	var cls_h: Dictionary = Gore3D.classify_gun_hit(zc, from_h, Vector3(0.0, 0.0, -1.0), 4.0)
	var from_c: Vector3 = zc.global_position + Vector3(0.0, 1.15, 4.0)
	var cls_c: Dictionary = Gore3D.classify_gun_hit(zc, from_c, Vector3(0.0, 0.0, -1.0), 4.0)
	var from_l: Vector3 = zc.global_position + Vector3(0.0, 0.45, 4.0)
	var cls_l: Dictionary = Gore3D.classify_gun_hit(zc, from_l, Vector3(0.0, 0.0, -1.0), 4.0)
	(check as Callable).call("zone_classify", String(cls_h["zone"]) == "head" and String(cls_c["zone"]) == "torso" and (String(cls_l["zone"]) == "pelvis" or String(cls_l["zone"]) == "legs"))

	# 7) 霰弹爆头：整颗头炸碎（不出整头肉块，骨片+脑浆碎块多枚）
	var e := spawn_zombie("walker", Vector3(4.6, 0.0, 5.0), false)
	e.player = null
	e.aggro_range = 0.0
	e.hp = 40.0
	e._bar.visible = false
	await get_tree().physics_frame
	var gib_e0: int = get_tree().get_nodes_in_group("gore_gibs").size()
	e.take_damage(60.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "shotgun", "zone": "head", "ray_dir": Vector3(0.0, 0.0, -1.0)})
	(check as Callable).call("shotgun_head_burst", e._gore_head_gone and e.dead and not e.model.head.visible and get_tree().get_nodes_in_group("gore_gibs").size() >= gib_e0 + 6)

	# 8) 其它武器不崩：地刺（零方向 dir）/ 火把 / 踢击 / 镐 / 撬棍 / 铲
	var f := spawn_zombie("walker", Vector3(-4.4, 0.0, 3.4), false)
	f.player = null
	f.aggro_range = 0.0
	f.max_hp = 400.0
	f.hp = 400.0
	f._bar.visible = false
	await get_tree().physics_frame
	f.take_damage(18.0, Vector3.ZERO, null, {"weapon": "spike"})
	f.take_damage(26.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "torch"})
	f.take_damage(20.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "kick"})
	f.take_damage(20.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "stone_pickaxe", "slash": "V"})
	f.take_damage(10.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "crowbar", "slash": "V"})
	f.take_damage(10.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "shovel", "slash": "V"})
	(check as Callable).call("misc_weapons_safe", not f.dead and f.hp < 399.0)

	# 9) 真实开火链路（player.model.fire_gun → classify → ctx → 丧尸 gore）：连开几枪必须有爆头/贯穿
	player.global_position = Vector3(0.0, 0.0, 7.5)
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.model.equip_weapon("pistol")
	player.model.set_gun_aim(true)
	for i in 12:
		await get_tree().physics_frame
	var g := spawn_zombie("walker", Vector3(0.0, 0.0, 3.9), false)
	g.player = null
	g.aggro_range = 0.0
	g.max_hp = 400.0
	g.hp = 400.0
	g._bar.visible = false
	g.yaw = PI
	g.rotation.y = PI
	g.facing = Vector3(0.0, 0.0, 1.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var live_ok := false
	var hc_live: int = g.model.head.get_child_count()
	for i in 60:
		await get_tree().physics_frame
		player.look_at_pos(g.global_position)
		if absf(wrapf(player._look_yaw - player.yaw, -PI, PI)) < 0.04 and player.model._gun_cd <= 0.0 and player.model._gun_aim > 0.9:
			if player.model.fire_gun():
				# 爆头（致死→头没了 / 非致死→头上多出弹孔贴片）或贯穿躯干（血洞计数）任一都算接上 gore
				live_ok = g._gore_head_gone or g._gore_torso_holes > 0 or g.model.head.get_child_count() > hc_live
				break
	(check as Callable).call("live_fire_ctx", live_ok)

	# 10) 断臂丧尸仍能正常被打死（R 斜劈致死斩首）
	d.hp = 10.0
	d.take_damage(34.0, Vector3(0.0, 0.0, -1.0), player, {"weapon": "machete", "slash": "R"})
	(check as Callable).call("after_holes_decap_kill", d.dead and d._gore_head_gone)

	print("GORE_RESULT pass=%d fail=%d items=%s" % [int(cnts["pass"]), int(cnts["fail"]), ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


# —————————————————— v0.57 丧尸命中爆浆（断肢/飞头/爆头/贯穿躯干）正式俯视角 HUD 演示（--goredemo）——————————————————

func _gd_spawn(kind: String, pos: Vector3, yaw_rad: float, hp_v: float = -1.0) -> Zombie3D:
	var z := spawn_zombie(kind, pos, false)
	if z == null:
		return null
	z.player = null
	z.aggro_range = 0.0
	z.force_chase = false
	z.yaw = yaw_rad
	z.rotation.y = yaw_rad
	z.facing = Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
	if hp_v > 0.0:
		z.max_hp = hp_v
		z.hp = hp_v
		if z._bar != null:
			z._bar.visible = false
	return z


func _gd_fire_at(z: Node3D) -> bool:
	if z == null or not is_instance_valid(z) or bool(z.get("dead")):
		return false
	var m: Humanoid = player.model
	if m == null or not m.is_gun_equipped():
		return false
	m.set_gun_aim(true)
	player.look_at_pos(z.global_position)
	var err: float = absf(wrapf(player._look_yaw - player.yaw, -PI, PI))
	if err > 0.05 or m.is_reloading() or m.is_switching() or m._gun_cd > 0.0 or m._gun_aim < 0.94:
		return false
	if m.weapon_kind == "shotgun" and m.is_cycling_bolt():
		return false
	if not m.fire_gun():
		return false
	print("[GORE_DEMO] t=%.2f %s fire -> hp=%.0f dead=%s holes=%d head_gone=%s armL=%s armR=%s" % [_gd_t, m.weapon_kind, float(z.get("hp")), str(bool(z.get("dead"))), int(z.get("_gore_torso_holes")), str(bool(z.get("_gore_head_gone"))), str(bool(z.get("_gore_arm_l_gone"))), str(bool(z.get("_gore_arm_r_gone")))])
	return true


func _run_goredemo(delta: float) -> void:
	_gd_t += delta
	var t := _gd_t
	if _bd_once(9000, t >= 0.02):
		_bd_clear_area(Vector3(0.0, 0.0, 2.0), 26.0)
		player.global_position = Vector3(0.0, 0.0, 4.6)
		player.reset_motion()
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.demo_crouch = false
		player.model.equip_weapon("machete")
		player.model.set_gun_aim(false)
		hud.title_alpha = 0.0
		hud.show_toast("v0.57 命中爆浆：柴刀断肢·斩首 | 手枪爆头 | 步枪贯穿 | 霰弹爆颅")
	# —— 1) 柴刀三连击 V→L→R：斜劈血口 → 横扫削断胳膊 → 反斜劈斩首 ——
	if _bd_once(9001, t >= 0.55):
		_gd_z["A"] = _gd_spawn("walker", Vector3(0.05, 0.0, 3.10), PI)
	if _bd_once(9002, t >= 0.80):
		player.try_attack()
		print("[GORE_DEMO] t=%.2f machete slash_v=%d slash=%s" % [t, player.model.slash_v, player.model.slash_kind()])
	if _bd_once(9003, t >= 1.85):
		player.try_attack()
		print("[GORE_DEMO] t=%.2f machete slash_v=%d slash=%s" % [t, player.model.slash_v, player.model.slash_kind()])
	if _bd_once(9004, t >= 2.90):
		player.try_attack()
		print("[GORE_DEMO] t=%.2f machete slash_v=%d slash=%s" % [t, player.model.slash_v, player.model.slash_kind()])
	# —— 2) 间隔 >1.6s 回到 V 竖劈：一刀劈落头颅 ——
	if _bd_once(9005, t >= 3.70):
		_gd_z["B"] = _gd_spawn("walker", Vector3(-1.05, 0.0, 3.55), PI, 30.0)
	if _bd_once(9006, t >= 4.80):
		player.try_attack()
		print("[GORE_DEMO] t=%.2f machete slash_v=%d slash=%s" % [t, player.model.slash_v, player.model.slash_kind()])
	# —— 3) 手枪瞄准爆头 ——
	if _bd_once(9007, t >= 5.60):
		player.switch_weapon("pistol")
	if _bd_once(9008, t >= 6.30):
		_gd_z["C"] = _gd_spawn("walker", Vector3(1.05, 0.0, 0.75), PI, 18.0)
	if t >= 6.55 and int(_gd_fired.get("C", 0)) < 4 and t - _gd_last_fire_t >= 0.32:
		var zc = _gd_z.get("C", null)
		if zc != null and is_instance_valid(zc) and not bool(zc.get("dead")):
			if _gd_fire_at(zc):
				_gd_fired["C"] = int(_gd_fired.get("C", 0)) + 1
				_gd_last_fire_t = t
	# —— 4) 蹲姿步枪 4 连点：子弹贯穿干瘪躯干（入口洞 + 背后出口洞 + 背后喷血） ——
	if _bd_once(9009, t >= 8.10):
		player.switch_weapon("rifle")
		player.demo_crouch = true
	if _bd_once(9010, t >= 8.75):
		_gd_z["D"] = _gd_spawn("walker", Vector3(0.0, 0.0, 0.50), PI)
	if t >= 9.05 and int(_gd_fired.get("D", 0)) < 4 and t - _gd_last_fire_t >= 0.62:
		var zd = _gd_z.get("D", null)
		if zd != null and is_instance_valid(zd) and not bool(zd.get("dead")):
			if _gd_fire_at(zd):
				_gd_fired["D"] = int(_gd_fired.get("D", 0)) + 1
				_gd_last_fire_t = t
	# —— 5) 霰弹近距轰头 ——
	if _bd_once(9011, t >= 12.30):
		player.demo_crouch = false
		player.switch_weapon("shotgun")
	if _bd_once(9012, t >= 12.90):
		_gd_z["E"] = _gd_spawn("walker", Vector3(-1.25, 0.0, 2.95), PI, 60.0)
	if t >= 13.15 and int(_gd_fired.get("E", 0)) < 2 and t - _gd_last_fire_t >= 0.85:
		var ze = _gd_z.get("E", null)
		if ze != null and is_instance_valid(ze) and not bool(ze.get("dead")):
			if _gd_fire_at(ze):
				_gd_fired["E"] = int(_gd_fired.get("E", 0)) + 1
				_gd_last_fire_t = t
	if _bd_once(9013, t >= 15.60):
		player.model.set_gun_aim(false)
		hud.show_toast("断肢 · 斩首 · 爆头 · 贯穿躯干：血泊与飞散肉块留在地上")


# v0.58 氛围验收（--atmoshot）：正式俯视角 + 手机 HUD，15s
# 走土路（路边蹲地吃尸的丧尸/补给箱/长影子）→ 柴刀三连击斩首出血泊 → 切手枪爆头 → 斜走收尾看尘霾与暗角
func _run_atmoshot(delta: float) -> void:
	_atm_t += delta
	var t := _atm_t
	if _bd_once(9300, t >= 0.02):
		_bd_clear_area(Vector3(0.0, 0.0, -4.0), 30.0)
		_build_ambient_corpses()
		_spawn_crate_at(Vector3(3.2, 0.0, -3.4), 11)
		_spawn_crate_at(Vector3(-3.8, 0.0, -2.4), 23)
		player.global_position = Vector3(0.0, 0.0, 0.0)
		player.reset_motion()
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.demo_crouch = false
		player.model.equip_weapon("machete")
		player.model.set_gun_aim(false)
		hud.title_alpha = 0.0
		hud.show_toast("v0.58 氛围：黄昏逆光 · 尘霾纵深 · 冷暗部 · 暗角胶片颗粒")
	player.demo_control = true
	player.demo_run = false
	player.demo_crouch = false
	# 1) 沿土路往前走（0.75–2.85s）
	if t >= 0.75 and t < 2.85:
		player.demo_move = Vector3(0.0, 0.0, -1.0)
	elif t < 9.40:
		player.demo_move = Vector3.ZERO
	# 2) 柴刀三连击（V→L→R，第三刀致命斩首）
	if _bd_once(9301, t >= 3.30):
		_atm_z["A"] = _gd_spawn("walker", player.global_position + Vector3(0.15, 0.0, -1.55), PI)
	if _bd_once(9302, t >= 3.75):
		player.try_attack()
	if _bd_once(9303, t >= 4.80):
		player.try_attack()
	if _bd_once(9304, t >= 5.85):
		player.try_attack()
	# 3) 手枪爆头
	if _bd_once(9305, t >= 6.85):
		player.switch_weapon("pistol")
	if _bd_once(9306, t >= 7.45):
		_atm_z["B"] = _gd_spawn("walker", player.global_position + Vector3(1.15, 0.0, -3.00), PI, 18.0)
	if t >= 7.68 and _atm_fired < 2:
		var zb = _atm_z.get("B", null)
		if zb != null and is_instance_valid(zb) and not bool(zb.get("dead")):
			if _gd_fire_at(zb):
				_atm_fired += 1
	# 4) 切回柴刀斜走收尾（9.4–11.2s），然后站定看环境
	if _bd_once(9307, t >= 9.40):
		player.switch_weapon("machete")
	if t >= 9.60 and t < 11.20:
		player.demo_move = Vector3(-0.55, 0.0, -0.85)
	elif t >= 11.20:
		player.demo_move = Vector3.ZERO
	if _bd_once(9308, t >= 12.40):
		hud.show_toast("黄昏逆光 · 长影 · 尘霾暗角：材质与光照压掉塑料平光感")


# v0.60 物资箱验收（--cratedemo）：俯视角 + 手机 HUD，11s
# 去高亮（无光圈/信标/屏幕标签）· 4 种样式并排（医疗木箱/弹药箱/金属货箱/木条箱）→ 走到弹药箱前停稳自动搜刮开盖
func _run_cratedemo(delta: float) -> void:
	_cd_t += delta
	var t := _cd_t
	if _bd_once(9400, t >= 0.02):
		_bd_clear_area(Vector3(0.0, 0.0, -1.0), 30.0)
		_spawn_crate_at(Vector3(-3.00, 0.0, -1.90), 0)   # 样式 0：军绿医疗木箱
		_spawn_crate_at(Vector3(-1.00, 0.0, -1.90), 1)   # 样式 1：军用弹药箱
		_spawn_crate_at(Vector3(1.00, 0.0, -1.90), 2)    # 样式 3：灰蓝金属货箱
		_spawn_crate_at(Vector3(3.00, 0.0, -1.90), 4)    # 样式 2：原木板条箱
		player.global_position = Vector3(0.0, 0.0, 0.85)
		player.reset_motion()
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.demo_crouch = false
		player.model.equip_weapon("machete")
		player.model.set_gun_aim(false)
		hud.title_alpha = 0.0
		hud.show_toast("v0.60 补给箱：去掉高亮 · 4 种样式（医疗箱 / 弹药箱 / 金属货箱 / 木条箱）")
	player.demo_control = true
	player.demo_run = false
	player.demo_crouch = false
	# 1) 站定看四种样式（0.3–3.1s，前半段镜头推近看外观）
	if t >= 0.30 and t < 3.10:
		player.demo_move = Vector3.ZERO
	# 2) 走到弹药箱前停下（3.1–4.4s）
	elif t >= 3.10 and t < 4.40:
		var tgt := Vector3(-1.85, 0.0, -1.35)
		var dir := tgt - player.global_position
		dir.y = 0.0
		player.demo_move = dir.normalized() if dir.length() > 0.10 else Vector3.ZERO
	else:
		player.demo_move = Vector3.ZERO
	# 3) 停稳后自动搜刮 3.2s：蹲下翻找 → 读条 → 开盖掉物资（演示模式不跑生存核心，这里按同一套规则驱动）
	var ac: Node3D = _crates[1] if _crates.size() > 1 else null
	if ac != null and is_instance_valid(ac):
		var near_d := Vector2(ac.global_position.x - player.global_position.x, ac.global_position.z - player.global_position.z).length()
		var rummaging: bool = near_d < 2.15 and float(player.speed) < 0.65 and t >= 4.20 and not bool(ac.looted)
		if player.model != null:
			player.model.loot_active = rummaging
			player.model.loot_target = ac if rummaging else null
		if rummaging:
			if not ac.lid_open:
				ac.open_lid()
			ac.set_search_progress(float(ac.search_p) + delta / 3.2)
			player.gather_prompt = "正在搜刮补给箱… %d%%（搜刮中）" % int(float(ac.search_p) * 100.0)
			if float(ac.search_p) >= 1.0:
				_open_loot_crate(ac)
		elif near_d < 2.15 and not ac.looted:
			player.gather_prompt = "停下站稳即可搜刮补给箱"
	if _bd_once(9401, t >= 7.60):
		hud.show_toast("站定自动搜刮 3.2s 开盖 · 箱子本身不再带光圈/信标/屏幕标签")
	# v0.86 补给箱演示：开盖掉在地上的物资同样走近亮金圈 +「拾取」主键（正式游玩由 _update_survival 每帧驱动）
	if t >= 4.20:
		_update_ground_interact()


func _run_cratedemo_cam(delta: float) -> void:
	if cam == null or player == null:
		return
	if _cd_t >= 3.15:
		return
	# 前半段：与正式俯视角同角度推近，凑近看 4 种箱子的外观细节（HUD 照常显示）
	var focus := Vector3(0.0, 0.25, -0.55)
	var off := Vector3(0.0, 6.2, 4.3)
	cam.global_position = cam.global_position.lerp(focus + off, clampf(delta * 6.0, 0.0, 1.0))
	cam.look_at(focus, Vector3.UP)


# v0.61 废弃车验收（--cardemo）：俯视角 + 手机 HUD，13s
# 5 种废弃车一字排开（轿车 / 两厢 / 皮卡 / 厢货 / 烧毁）→ 先全景，再贴近从左到右过一遍
func _run_cardemo(delta: float) -> void:
	_car_t += delta
	var t := _car_t
	if _bd_once(9500, t >= 0.02):
		_bd_clear_area(Vector3(0.0, 0.0, -0.5), 30.0)
		var xs := [-5.6, -2.8, 0.0, 2.8, 5.6]
		var yaws := [0.0, 0.10, -0.06, 0.08, 0.0]
		for i in 5:
			_spawn_wreck(Vector3(xs[i], 0.0, -0.4), i, rad_to_deg(yaws[i]), 201 + i, 1.0)
		player.global_position = Vector3(0.0, 0.0, 4.6)
		player.reset_motion()
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.demo_crouch = false
		player.model.equip_weapon("machete")
		player.model.set_gun_aim(false)
		hud.title_alpha = 0.0
		hud.show_toast("v0.61 废弃车：锈蚀轿车 / 褪色两厢 / 皮卡 / 厢式货车 / 烧毁车壳")
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	if _bd_once(9501, t >= 3.7):
		hud.show_toast("车漆褪色 + 锈斑 + 落灰流痕 · 破窗碎玻璃 / 亏气胎 / 甩开的车门 / 缺轮垫砖")
	# 第三段（12.5s 起）：切回正式跟拍镜头，走到土路边看实际摆放的抛锚轿车
	if _bd_once(9502, t >= 12.45):
		player.global_position = Vector3(-9.2, 0.0, 4.4)
		player.reset_motion()
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		_cam_pos = player.global_position + CAM_OFFSET
		hud.show_toast("土路沿线与路边散落的废弃车（障碍物碰撞已加，走不过去）")


func _run_cardemo_cam(delta: float) -> void:
	if cam == null or player == null:
		return
	var t := _car_t
	var focus: Vector3
	var off: Vector3
	if t >= 12.45:
		return
	if t < 3.6:
		focus = Vector3(0.0, 0.45, -0.20)
		off = Vector3(0.0, 11.4, 8.4)
	elif t < 11.4:
		var u := smoothstep(3.6, 11.4, t)
		focus = Vector3(lerpf(-4.9, 4.9, u), 0.45, -0.30)
		off = Vector3(0.0, 7.8, 5.8)
	else:
		var v := smoothstep(11.4, 12.4, t)
		focus = Vector3(lerpf(4.9, 0.0, v), 0.45, -0.20)
		off = Vector3(0.0, lerpf(7.8, 11.4, v), lerpf(5.8, 8.4, v))
	cam.global_position = focus + off
	cam.look_at(focus, Vector3.UP)


# v0.62 探照灯验收（--lightdemo）：正式俯视角 + 手机 HUD，15s
# 站在空地上看瞭望塔探照灯左右来回扫（光锥/浮尘/地面光斑扫过丧尸、补给箱、废车）→ 走到塔脚近看灯头回转
func _run_lightdemo(delta: float) -> void:
	_light_t += delta
	var t := _light_t
	if _bd_once(9600, t >= 0.02):
		_bd_clear_area(Vector3(6.0, 0.0, -8.0), 18.0)
		# 三只丧尸 + 补给箱都摆在下摆弧线上（塔前 3.8m 的弧），光斑左右扫时实打实从它们身上压过去
		_gd_spawn("walker", Vector3(5.54, 0.0, -9.95), PI + 0.30)
		_gd_spawn("walker", Vector3(7.73, 0.0, -9.34), PI - 0.10)
		_gd_spawn("walker", Vector3(9.93, 0.0, -10.14), PI - 0.35)
		_spawn_crate_at(Vector3(8.77, 0.0, -9.53), 41)
		player.global_position = Vector3(6.6, 0.0, -5.6)
		player.reset_motion()
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.demo_crouch = false
		player.model.equip_weapon("machete")
		player.model.set_gun_aim(false)
		_cam_pos = player.global_position + CAM_OFFSET
		hud.title_alpha = 0.0
		hud.show_toast("v0.64 光线：暖白探照灯 × 冷蓝夜色 · 光斑压在草地和人身上")
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	# 1) 0–5.2s 站定看光束扫过空地；2) 5.2–8.6s 走到塔脚看灯头
	if t >= 5.20 and t < 8.60:
		var tgt := Vector3(6.9, 0.0, -11.95)
		var dir := tgt - player.global_position
		dir.y = 0.0
		player.demo_move = dir.normalized() if dir.length() > 0.12 else Vector3.ZERO
	if _bd_once(9601, t >= 8.60):
		player.global_position = Vector3(6.9, 0.0, -11.95)
		player.reset_motion()
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		_cam_pos = player.global_position + CAM_OFFSET
		hud.show_toast("灯头回转 · 体积光锥 · 光束里的浮尘 · 地面光斑左右扫")


# ══════════════════════════════════════════════════════════════════
# v0.66 局部地图「营地 + 周边」128×128m：道路/河、四个分区、两个出口、分区常驻丧尸
# 数据都在 scripts/world_map3d.gd；这里只负责按数据把东西摆出来。
# ══════════════════════════════════════════════════════════════════

# 地表分区权重贴图（128×128 采样，覆盖整个地图）：r=林地苔绿 g=采石灰粉 b=河滩泥
func _make_zone_tex() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var cell := WorldMap3D.SIZE / float(n)
	for j in n:
		var z := -WorldMap3D.HALF + (float(j) + 0.5) * cell
		for i in n:
			var x := -WorldMap3D.HALF + (float(i) + 0.5) * cell
			var w := WorldMap3D.ground_weights(Vector2(x, z))
			img.set_pixel(i, j, Color(w.x, w.y, w.z, w.w))
	return ImageTexture.create_from_image(img)


# 沿折线生成贴地条带网格（每 2m 一段）：UV.x 横向 0..1，UV.y 沿路里程（米）
func _make_ribbon(pts: Array, half_w: float, y: float) -> ArrayMesh:
	var cs: Array[Vector2] = []
	var ds: Array[float] = []
	var acc := 0.0
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg := a.distance_to(b)
		if seg < 0.001:
			continue
		var steps: int = maxi(1, int(ceil(seg / 2.0)))
		for k in range(steps + 1):
			if i > 0 and k == 0:
				continue
			var u := float(k) / float(steps)
			cs.append(a.lerp(b, u))
			ds.append(acc + seg * u)
		acc += seg
	var n := cs.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in n:
		var pj: Vector2 = cs[j]
		var pa: Vector2 = cs[maxi(j - 1, 0)]
		var pb: Vector2 = cs[mini(j + 1, n - 1)]
		var tan := pb - pa
		if tan.length() < 0.0001:
			tan = Vector2(0.0, -1.0)
		tan = tan.normalized()
		var perp := Vector2(-tan.y, tan.x)
		var l := pj + perp * half_w
		var r := pj - perp * half_w
		verts.append(Vector3(l.x, y, l.y))
		verts.append(Vector3(r.x, y, r.y))
		norms.append(Vector3.UP)
		norms.append(Vector3.UP)
		uvs.append(Vector2(0.0, ds[j]))
		uvs.append(Vector2(1.0, ds[j]))
	for j in n - 1:
		var a0 := j * 2
		idx.append_array(PackedInt32Array([a0, a0 + 1, a0 + 2, a0 + 1, a0 + 3, a0 + 2]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func _build_roads_river() -> void:
	var root := Node3D.new()
	root.name = "Roads"
	add_child(root)
	# 主公路（沥青）
	var rmat := ShaderMaterial.new()
	rmat.shader = load("res://shaders/road_strip.gdshader")
	var rd := MeshInstance3D.new()
	rd.name = "MainRoad"
	rd.mesh = _make_ribbon(WorldMap3D.ROAD_PTS, WorldMap3D.ROAD_HALF_W, 0.02)
	rd.material_override = rmat
	rd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(rd)
	# 土路支线
	var tmat := ShaderMaterial.new()
	tmat.shader = load("res://shaders/road_strip.gdshader")
	tmat.set_shader_parameter("is_dirt", 1.0)
	for i in WorldMap3D.TRACKS.size():
		var td := MeshInstance3D.new()
		td.name = "Track%d" % i
		td.mesh = _make_ribbon(WorldMap3D.TRACKS[i], WorldMap3D.TRACK_HALF_W, 0.03)
		td.material_override = tmat
		td.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(td)
	# 南侧河面
	var wm := MeshInstance3D.new()
	wm.name = "River"
	var pm := PlaneMesh.new()
	pm.size = Vector2(WorldMap3D.SIZE + 12.0, 13.5)
	wm.mesh = pm
	wm.position = Vector3(0.0, 0.035, WorldMap3D.RIVER_NORTH_Z + 5.2)
	var wmat := ShaderMaterial.new()
	wmat.shader = load("res://shaders/river_water.gdshader")
	wmat.set_shader_parameter("shore_z", WorldMap3D.RIVER_NORTH_Z)
	wm.material_override = wmat
	wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wm)


func _build_zone_places() -> void:
	var root := Node3D.new()
	root.name = "ZonePlaces"
	add_child(root)
	_build_woods(root)
	_build_quarry(root)
	_build_gas_station(root)
	_build_exits(root)
	_build_border_rocks()


# —— 西北林地：46 棵树 + 林边麻丛 + 散石 ——
func _build_woods(root: Node3D) -> void:
	var rg := RandomNumberGenerator.new()
	rg.seed = 5151
	var placed := 0
	var tries := 0
	while placed < 46 and tries < 700:
		tries += 1
		var ang := rg.randf_range(0.0, TAU)
		var rr := sqrt(rg.randf()) * WorldMap3D.WOODS_R
		var x: float = WorldMap3D.WOODS_C.x + cos(ang) * rr
		var z: float = WorldMap3D.WOODS_C.y + sin(ang) * rr
		if absf(x) > 56.5 or absf(z) > 56.5:
			continue
		if WorldMap3D.dist_to_track(Vector2(x, z)) < 3.3 or WorldMap3D.dist_to_road(Vector2(x, z)) < 4.2:
			continue
		var p := Vector3(x, 0.0, z)
		if not _far_from(_tree_positions, p, 2.6):
			continue
		_spawn_tree(p, 4000 + placed, rg.randf_range(0.92, 1.36))
		placed += 1
	var hemp := 0
	tries = 0
	while hemp < 9 and tries < 240:
		tries += 1
		var ang2 := rg.randf_range(0.0, TAU)
		var rr2 := rg.randf_range(WorldMap3D.WOODS_R * 0.60, WorldMap3D.WOODS_R + 1.5)
		var hx: float = WorldMap3D.WOODS_C.x + cos(ang2) * rr2
		var hz: float = WorldMap3D.WOODS_C.y + sin(ang2) * rr2
		if absf(hx) > 56.0 or absf(hz) > 56.0:
			continue
		if WorldMap3D.dist_to_track(Vector2(hx, hz)) < 2.2:
			continue
		_spawn_hemp(Vector3(hx, 0.0, hz), 4500 + hemp, rg.randf_range(0.95, 1.2))
		hemp += 1
	var rocks := 0
	tries = 0
	while rocks < 5 and tries < 80:
		tries += 1
		var a3 := rg.randf_range(0.0, TAU)
		var r3 := rg.randf_range(3.0, WorldMap3D.WOODS_R - 2.0)
		var rx: float = WorldMap3D.WOODS_C.x + cos(a3) * r3
		var rz: float = WorldMap3D.WOODS_C.y + sin(a3) * r3
		if WorldMap3D.dist_to_track(Vector2(rx, rz)) < 2.4:
			continue
		_spawn_rock(Vector3(rx, 0.0, rz), 4700 + rocks, rg.randf_range(0.8, 1.3))
		rocks += 1


# —— 东北采石坑：半圈大孤石坑壁 + 16 块可采矿石 + 破木箱锈桶 ——
func _build_quarry(root: Node3D) -> void:
	var rg := RandomNumberGenerator.new()
	rg.seed = 6262
	var c := WorldMap3D.QUARRY_C
	var stone_c := Color(0.37, 0.36, 0.345)
	var stone_dk := Color(0.28, 0.275, 0.265)
	var bang := [-100.0, -58.0, -16.0, 22.0, 78.0]
	for i in bang.size():
		var a := deg_to_rad(float(bang[i]))
		var rr := rg.randf_range(1.75, 2.45)
		var bx: float = c.x + cos(a) * 11.0
		var bz: float = c.y + sin(a) * 11.0
		var col: Color = stone_c.lerp(stone_dk, rg.randf_range(0.0, 0.8))
		_pmesh(root, FX3D.faceted_sphere(rr, 6, 4, 0.3), col, Vector3(bx, rr * 0.52, bz),
			Vector3(rg.randf_range(-0.2, 0.2), rg.randf_range(0.0, TAU), rg.randf_range(-0.15, 0.15)), Vector3(1.0, 0.74, 0.94), 0.98)
		_psolid(Vector3(bx, rr * 0.6, bz), Vector3(rr * 1.6, rr * 1.3, rr * 1.6))
	var placed := 0
	var tries := 0
	var pts: Array = []
	while placed < 16 and tries < 600:
		tries += 1
		var ang := rg.randf_range(0.0, TAU)
		var rd := sqrt(rg.randf()) * 9.2
		var x: float = c.x + cos(ang) * rd
		var z: float = c.y + sin(ang) * rd
		if WorldMap3D.dist_to_track(Vector2(x, z)) < 2.5:
			continue
		var p := Vector3(x, 0.0, z)
		if not _far_from(pts, p, 1.9) or not _far_from(_rock_positions, p, 2.4):
			continue
		_spawn_rock(p, 4800 + placed, rg.randf_range(1.1, 1.75))
		pts.append(p)
		placed += 1
	_barrel(root, Vector3(31.3, 0.0, -41.1), 0.35, 0.96, Color(0.33, 0.21, 0.15), Color(0.20, 0.14, 0.10), Color(0.18, 0.15, 0.12))
	_barrel(root, Vector3(37.8, 0.0, -39.6), 0.33, 0.92, Color(0.30, 0.20, 0.15), Color(0.19, 0.13, 0.10), Color(0.18, 0.15, 0.12))
	_crate(root, Vector3(36.7, 0.0, -40.4), 0.82, 0.5, Color(0.38, 0.29, 0.20), Color(0.26, 0.19, 0.13))
	_pbox(root, Vector3(1.6, 0.08, 0.85), Color(0.40, 0.31, 0.21), Vector3(35.2, 0.42, -40.0), Vector3(0.1, 0.7, 0.55), 0.014)
	_pbox(root, Vector3(1.35, 0.07, 0.11), Color(0.33, 0.25, 0.17), Vector3(35.6, 0.08, -39.2), Vector3(0.02, -0.5, 0.04), 0.014)


# —— 东侧加油站：水泥台 + 顶棚 + 两台油泵 + 可进人的便利店 + 两只卧式油罐 + 杂物 ——
func _build_gas_station(root: Node3D) -> void:
	var concrete := Color(0.40, 0.40, 0.385)
	var concrete_dk := Color(0.29, 0.29, 0.28)
	var steel := Color(0.36, 0.38, 0.40)
	var steel_dk := Color(0.20, 0.22, 0.24)
	var roof := Color(0.48, 0.47, 0.43)
	var cream := Color(0.62, 0.58, 0.46)
	var red_f := Color(0.50, 0.24, 0.20)
	var glass_dk := Color(0.06, 0.07, 0.08)
	var y0 := 0.10
	_pbox(root, Vector3(15.6, 0.10, 11.4), concrete_dk, Vector3(51.6, 0.05, -28.9), Vector3.ZERO, 0.0, 0.98)

	# 顶棚：四柱 + 屋面板 + 奶油/红条檐口
	for cx in [46.8, 53.3]:
		for cz in [-32.0, -27.3]:
			_pbox(root, Vector3(0.34, 3.05, 0.34), steel, Vector3(cx, y0 + 1.525, cz), Vector3.ZERO, 0.03)
			_psolid(Vector3(cx, 1.6, cz), Vector3(0.5, 3.2, 0.5))
	var crect := Rect2(45.6, -32.8, 8.9, 6.3)
	_fade_box(root, Vector3(8.6, 0.28, 5.9), roof, Vector3(50.05, 3.36, -29.65), Vector3(0.0, 0.0, 0.018), 0.03, 0.95, crect)
	_fade_box(root, Vector3(8.7, 0.40, 0.12), cream, Vector3(50.05, 3.32, -26.68), Vector3.ZERO, 0.02, 0.95, crect)
	_fade_box(root, Vector3(8.7, 0.11, 0.13), red_f, Vector3(50.05, 3.24, -26.67), Vector3.ZERO, 0.02, 0.95, crect)
	for fx in [45.73, 54.37]:
		_fade_box(root, Vector3(0.12, 0.40, 5.9), cream, Vector3(fx, 3.32, -29.65), Vector3.ZERO, 0.02, 0.95, crect)
		_fade_box(root, Vector3(0.12, 0.11, 5.9), red_f, Vector3(fx, 3.24, -29.65), Vector3.ZERO, 0.02, 0.95, crect)
	# 棚下熄掉的旧灯管（一根歪垂下来）
	_fade_box(root, Vector3(1.5, 0.06, 0.20), Color(0.50, 0.52, 0.50), Vector3(51.6, 3.16, -29.4), Vector3.ZERO, 0.015, 0.95, crect)
	_fade_box(root, Vector3(1.5, 0.06, 0.20), Color(0.46, 0.48, 0.47), Vector3(48.5, 3.02, -29.4), Vector3(0.0, 0.0, 0.42), 0.015, 0.95, crect)

	# 加油岛 + 两台油泵（东边那台被打歪烧黑）
	_pbox(root, Vector3(0.95, 0.16, 4.3), concrete, Vector3(50.0, y0 + 0.08, -29.6), Vector3.ZERO, 0.03)
	_psolid(Vector3(50.0, 0.3, -29.6), Vector3(0.95, 0.5, 4.3))
	for i in 2:
		var pz := -30.9 + float(i) * 2.2
		var body_c: Color = cream if i == 0 else red_f
		var tilt := 0.0 if i == 0 else 0.10
		_pbox(root, Vector3(0.56, 1.42, 0.42), body_c, Vector3(50.0, y0 + 0.16 + 0.71, pz), Vector3(0.0, 0.0, tilt), 0.035)
		_pbox(root, Vector3(0.60, 0.12, 0.46), steel_dk, Vector3(50.0 - tilt * 0.7, y0 + 0.16 + 1.48, pz), Vector3(0.0, 0.0, tilt), 0.025)
		_pbox(root, Vector3(0.32, 0.22, 0.03), glass_dk, Vector3(50.0 - tilt * 0.35, y0 + 0.16 + 1.12, pz + 0.22), Vector3(0.0, 0.0, tilt), 0.0, 0.4)
		if i == 0:
			_pbox(root, Vector3(0.05, 0.95, 0.05), steel_dk, Vector3(50.31, y0 + 0.9, pz), Vector3(0.08, 0.0, 0.0), 0.01)
			_pbox(root, Vector3(0.07, 0.16, 0.22), steel_dk, Vector3(50.33, y0 + 0.42, pz + 0.16), Vector3.ZERO, 0.015)
		_psolid(Vector3(50.0, 1.0, pz), Vector3(0.62, 1.6, 0.5))

	# 便利店（可进人：南墙门洞 + 破窗）
	var sx0 := 52.2
	var sx1 := 58.2
	var sz0 := -28.1
	var sz1 := -23.6
	var scx := 55.2
	var scz := -25.85
	var wh := 2.85
	_pbox(root, Vector3(6.2, wh, 0.22), concrete, Vector3(scx, y0 + wh * 0.5, sz0), Vector3.ZERO, 0.025)
	_psolid(Vector3(scx, wh * 0.5, sz0), Vector3(6.2, wh, 0.22))
	_pbox(root, Vector3(0.22, wh, 4.7), concrete, Vector3(sx0, y0 + wh * 0.5, scz), Vector3.ZERO, 0.025)
	_psolid(Vector3(sx0, wh * 0.5, scz), Vector3(0.22, wh, 4.7))
	_pbox(root, Vector3(0.22, wh, 4.7), concrete, Vector3(sx1, y0 + wh * 0.5, scz), Vector3.ZERO, 0.025)
	_psolid(Vector3(sx1, wh * 0.5, scz), Vector3(0.22, wh, 4.7))
	# 南墙：门洞 x 54.3~55.5，破窗 x 56.0~57.3（窗台 1.05 窗顶 2.05）
	_pbox(root, Vector3(2.1, wh, 0.22), concrete, Vector3(53.25, y0 + wh * 0.5, sz1), Vector3.ZERO, 0.025)
	_psolid(Vector3(53.25, wh * 0.5, sz1), Vector3(2.1, wh, 0.22))
	_pbox(root, Vector3(0.5, wh, 0.22), concrete, Vector3(55.75, y0 + wh * 0.5, sz1), Vector3.ZERO, 0.025)
	_psolid(Vector3(55.75, wh * 0.5, sz1), Vector3(0.5, wh, 0.22))
	_pbox(root, Vector3(1.3, 1.05, 0.22), concrete, Vector3(56.65, y0 + 0.525, sz1), Vector3.ZERO, 0.025)
	_psolid(Vector3(56.65, 0.525, sz1), Vector3(1.3, 1.05, 0.22))
	_pbox(root, Vector3(1.3, 0.80, 0.22), concrete, Vector3(56.65, y0 + 2.45, sz1), Vector3.ZERO, 0.025)
	_pbox(root, Vector3(0.9, wh, 0.22), concrete, Vector3(57.75, y0 + wh * 0.5, sz1), Vector3.ZERO, 0.025)
	_psolid(Vector3(57.75, wh * 0.5, sz1), Vector3(0.9, wh, 0.22))
	for dx in [54.26, 55.54]:
		_pbox(root, Vector3(0.14, 2.7, 0.28), steel_dk, Vector3(dx, y0 + 1.35, sz1), Vector3.ZERO, 0.02)
	_pbox(root, Vector3(1.5, 0.24, 0.28), steel_dk, Vector3(54.9, y0 + 2.70, sz1), Vector3.ZERO, 0.02)
	_pbox(root, Vector3(1.46, 0.08, 0.30), steel_dk, Vector3(56.65, y0 + 1.05, sz1), Vector3.ZERO, 0.02)
	_pbox(root, Vector3(1.46, 0.08, 0.30), steel_dk, Vector3(56.65, y0 + 2.05, sz1), Vector3.ZERO, 0.02)
	_pbox(root, Vector3(0.08, 0.92, 0.30), steel_dk, Vector3(55.96, y0 + 1.55, sz1), Vector3.ZERO, 0.02)
	_pbox(root, Vector3(0.08, 0.92, 0.30), steel_dk, Vector3(57.34, y0 + 1.55, sz1), Vector3.ZERO, 0.02)
	_pbox(root, Vector3(0.42, 0.50, 0.02), glass_dk, Vector3(56.2, y0 + 1.32, sz1 + 0.05), Vector3(0.0, 0.0, 0.5), 0.0, 0.3)
	_pbox(root, Vector3(0.36, 0.42, 0.02), glass_dk, Vector3(57.12, y0 + 1.30, sz1 + 0.05), Vector3(0.0, 0.0, -0.35), 0.0, 0.3)
	# 屋顶 + 招牌檐口 + 屋顶通风箱 + 半掩的店门板
	var srect := Rect2(51.9, -28.5, 6.8, 5.4)
	_fade_box(root, Vector3(6.8, 0.22, 5.0), roof, Vector3(scx, y0 + wh + 0.11, scz), Vector3.ZERO, 0.03, 0.95, srect)
	_fade_box(root, Vector3(6.86, 0.34, 0.14), cream, Vector3(scx, y0 + wh + 0.02, sz1 + 0.14), Vector3.ZERO, 0.02, 0.95, srect)
	_fade_box(root, Vector3(6.86, 0.11, 0.15), red_f, Vector3(scx, y0 + wh - 0.05, sz1 + 0.15), Vector3.ZERO, 0.02, 0.95, srect)
	_fade_box(root, Vector3(1.1, 0.45, 0.8), steel, Vector3(56.6, y0 + wh + 0.45, -26.5), Vector3.ZERO, 0.03, 0.95, srect)
	_pbox(root, Vector3(0.95, 1.9, 0.06), steel, Vector3(53.55, y0 + 0.96, sz1 + 0.36), Vector3(0.10, 0.30, 0.04), 0.02)
	# 室内：柜台 + 倒架 + 碎杂物
	_pbox(root, Vector3(3.0, 0.92, 0.55), Color(0.30, 0.26, 0.21), Vector3(55.9, y0 + 0.46, -27.5), Vector3.ZERO, 0.025)
	_psolid(Vector3(55.9, 0.46, -27.5), Vector3(3.0, 0.92, 0.55))
	_pbox(root, Vector3(0.5, 1.65, 0.42), Color(0.32, 0.33, 0.34), Vector3(52.62, y0 + 0.62, -25.4), Vector3(0.0, 0.0, 1.05), 0.02)
	_pbox(root, Vector3(0.7, 0.16, 0.5), Color(0.42, 0.30, 0.20), Vector3(54.4, y0 + 0.09, -26.2), Vector3(0.0, 0.6, 0.0), 0.015)
	_pbox(root, Vector3(0.5, 0.12, 0.4), Color(0.36, 0.30, 0.24), Vector3(57.1, y0 + 0.07, -25.0), Vector3(0.0, -0.3, 0.0), 0.015)

	# 卧式储油罐两只（棚西侧）
	var tank_cols := [Color(0.46, 0.40, 0.34), Color(0.50, 0.26, 0.21)]
	for i in 2:
		var tz := -27.4 - float(i) * 4.0
		var cm := CylinderMesh.new()
		cm.top_radius = 0.82
		cm.bottom_radius = 0.82
		cm.height = 3.2
		cm.radial_segments = 14
		_pmesh(root, cm, tank_cols[i], Vector3(44.9, y0 + 0.95, tz), Vector3(PI * 0.5, 0.0, 0.0), Vector3.ONE, 0.9)
		_pbox(root, Vector3(0.4, 0.16, 0.5), steel_dk, Vector3(44.9, y0 + 1.86, tz), Vector3.ZERO, 0.02)
		for dz in [-0.95, 0.95]:
			_pbox(root, Vector3(1.9, 0.42, 0.38), concrete, Vector3(44.9, y0 + 0.21, tz + float(dz)), Vector3.ZERO, 0.02)
		_psolid(Vector3(44.9, 1.0, tz), Vector3(1.75, 1.9, 3.3))

	# 杂物：锈桶、歪倒价目牌
	_barrel(root, Vector3(52.6, y0, -33.8), 0.34, 0.95, Color(0.34, 0.22, 0.15), Color(0.20, 0.14, 0.10), Color(0.18, 0.15, 0.12))
	_barrel(root, Vector3(58.6, y0, -30.4), 0.32, 0.9, Color(0.31, 0.20, 0.15), Color(0.19, 0.13, 0.10), Color(0.18, 0.15, 0.12))
	_pbox(root, Vector3(0.11, 2.9, 0.11), steel, Vector3(45.7, y0 + 1.45, -33.9), Vector3(0.0, 0.0, 0.06), 0.015)
	_pbox(root, Vector3(1.35, 0.85, 0.08), cream, Vector3(45.9, y0 + 2.65, -33.8), Vector3(0.0, 0.55, 0.22), 0.02)
	_pbox(root, Vector3(1.36, 0.16, 0.09), red_f, Vector3(45.93, y0 + 2.86, -33.78), Vector3(0.0, 0.55, 0.22), 0.02)


# —— 两个出口：东边公路红白路障；北边断桥（隔离墩 + 断口 + 护栏）——
func _build_exits(root: Node3D) -> void:
	var concrete := Color(0.42, 0.42, 0.40)
	var concrete_dk := Color(0.31, 0.31, 0.30)
	var steel := Color(0.38, 0.39, 0.40)
	var red_f := Color(0.52, 0.25, 0.21)
	var white_f := Color(0.66, 0.63, 0.55)
	var rp := RandomNumberGenerator.new()
	rp.seed = 8484

	# 东出口
	var ec := WorldMap3D.EXIT_EAST
	var edir := WorldMap3D.road_dir_at(ec.x, ec.y)
	var eperp := Vector2(-edir.y, edir.x)
	var yaw_along := atan2(-edir.y, edir.x)
	var yaw_perp := atan2(-eperp.y, eperp.x)
	for sgn in [-1.0, 1.0]:
		var pp: Vector2 = ec + eperp * (3.45 * sgn)
		for k in 4:
			_pbox(root, Vector3(0.26, 0.34, 0.26), red_f if k % 2 == 0 else white_f, Vector3(pp.x, 0.17 + 0.34 * float(k), pp.y), Vector3(0.0, yaw_along, 0.0), 0.02)
		_psolid(Vector3(pp.x, 0.7, pp.y), Vector3(0.34, 1.4, 0.34))
	_pbox(root, Vector3(6.9, 0.30, 0.11), red_f, Vector3(ec.x, 0.98, ec.y), Vector3(0.0, yaw_perp, 0.03), 0.02)
	_pbox(root, Vector3(6.9, 0.22, 0.10), white_f, Vector3(ec.x, 0.60, ec.y), Vector3(0.0, yaw_perp, -0.02), 0.02)
	for k in 4:
		var off: float = -2.55 + float(k) * 1.7
		var q: Vector2 = ec + eperp * off
		_pbox(root, Vector3(0.55, 0.31, 0.12), white_f, Vector3(q.x, 0.98, q.y), Vector3(0.0, yaw_perp, 0.03), 0.01)
	_psolid(Vector3(ec.x, 0.85, ec.y), Vector3(7.0, 1.7, 0.42), Vector3(0.0, yaw_perp, 0.0))
	var sp: Vector2 = ec - eperp * 4.3
	_pbox(root, Vector3(0.12, 2.3, 0.12), steel, Vector3(sp.x, 1.15, sp.y), Vector3(0.0, 0.0, 0.05), 0.02)
	_pbox(root, Vector3(1.7, 0.62, 0.08), white_f, Vector3(sp.x, 1.95, sp.y), Vector3(0.0, yaw_perp, 0.10), 0.02)
	_pbox(root, Vector3(0.95, 0.12, 0.09), red_f, Vector3(sp.x, 1.95, sp.y), Vector3(0.0, yaw_perp, 0.62), 0.02)
	_pbox(root, Vector3(0.95, 0.12, 0.09), red_f, Vector3(sp.x, 1.95, sp.y), Vector3(0.0, yaw_perp, -0.42), 0.02)

	# 北出口：断桥
	var nc := WorldMap3D.EXIT_NORTH
	for k in 3:
		var jx := -2.3 + float(k) * 2.3
		_pbox(root, Vector3(2.25, 0.82, 0.46), concrete, Vector3(nc.x + jx, 0.41, nc.y), Vector3(0.0, rp.randf_range(-0.06, 0.06), 0.0), 0.03)
		_psolid(Vector3(nc.x + jx, 0.45, nc.y), Vector3(2.25, 0.9, 0.46))
	_pbox(root, Vector3(6.8, 0.50, 9.2), concrete_dk, Vector3(nc.x, 0.25, -62.1), Vector3.ZERO, 0.0, 0.98)
	_pbox(root, Vector3(2.5, 0.22, 1.9), concrete_dk, Vector3(-8.4, 0.16, -56.2), Vector3(0.10, 0.3, 0.22), 0.03)
	_pbox(root, Vector3(0.05, 0.05, 0.95), Color(0.30, 0.20, 0.15), Vector3(-14.5, 0.40, -57.0), Vector3(0.18, 0.0, 0.06), 0.0)
	_pbox(root, Vector3(0.05, 0.05, 0.85), Color(0.30, 0.20, 0.15), Vector3(-13.0, 0.42, -56.95), Vector3(0.10, 0.2, -0.08), 0.0)
	_pbox(root, Vector3(0.05, 0.05, 0.75), Color(0.30, 0.20, 0.15), Vector3(-10.7, 0.44, -57.0), Vector3(0.22, 0.0, 0.05), 0.0)
	for side in [-1.0, 1.0]:
		var rx: float = nc.x + 3.35 * side
		for k in 4:
			var rz := -58.6 - float(k) * 2.0
			if side > 0.0 and k == 1:
				continue
			_pbox(root, Vector3(0.14, 1.05, 0.14), concrete, Vector3(rx, 1.02, rz), Vector3(0.0, 0.0, rp.randf_range(-0.10, 0.10)), 0.02)
		_pbox(root, Vector3(0.13, 0.12, 6.5), concrete, Vector3(rx, 1.46, -61.6), Vector3.ZERO, 0.02)
	_pbox(root, Vector3(0.11, 2.0, 0.11), steel, Vector3(-8.2, 1.0, -56.9), Vector3(0.0, 0.0, -0.08), 0.015)
	_pbox(root, Vector3(1.2, 0.8, 0.08), white_f, Vector3(-8.35, 1.75, -56.85), Vector3(0.05, 0.25, -0.25), 0.02)
	_pbox(root, Vector3(1.1, 0.12, 0.09), red_f, Vector3(-8.38, 1.72, -56.83), Vector3(0.05, 0.25, 0.05), 0.02)


# —— 地图边缘的滚石带（可行走范围外，当自然边界；给东出口、北断桥、南河让开口）——
func _build_border_rocks() -> void:
	var rg := RandomNumberGenerator.new()
	rg.seed = 9191
	var pts: Array = []
	for k in 15:
		var z := -55.0 + float(k) * 7.2 + rg.randf_range(-1.4, 1.4)
		pts.append(Vector3(-60.6 + rg.randf_range(-1.0, 0.8), 0.0, z))
	for k in 15:
		var z2 := -55.0 + float(k) * 7.2 + rg.randf_range(-1.4, 1.4)
		if z2 > -49.0 and z2 < -33.0:
			continue
		pts.append(Vector3(60.6 + rg.randf_range(-0.8, 1.0), 0.0, z2))
	for k in 15:
		var x3 := -56.0 + float(k) * 7.4 + rg.randf_range(-1.4, 1.4)
		if x3 > -18.0 and x3 < -6.0:
			continue
		pts.append(Vector3(x3, 0.0, -60.6 + rg.randf_range(-1.0, 0.8)))
	for i in pts.size():
		var p: Vector3 = pts[i]
		if not _far_from(_rock_positions, p, 2.8):
			continue
		_spawn_rock(p, 4900 + i, rg.randf_range(1.5, 2.3))


# 分区常驻丧尸（自由游玩 + 地图巡览演示时刷；营地 18m 内不刷）
func _build_zone_life() -> void:
	for s in WorldMap3D.ZOMBIE_SPAWNS:
		var p: Vector2 = s["pos"]
		spawn_zombie(String(s["kind"]), Vector3(p.x, 0.0, p.y), false)


# —— v0.66 地图巡览（--mapsweep）：正式俯视角 + HUD，逐区走一遍，每段打区名 toast ——
const MAPSWEEP_SHOTS := [
	{"t": 2.6, "pos": Vector2(1.5, 5.2), "move": Vector2(0.0, -1.0), "run": false, "label": "营地 · 瞭望塔探照灯 · 安全区（不刷丧尸）"},
	{"t": 2.4, "pos": Vector2(-31.3, 7.3), "move": Vector2(0.98, -0.20), "run": true, "label": "主公路 · 废弃车堵路，通向东西两端"},
	{"t": 2.2, "pos": Vector2(-34.2, -18.5), "move": Vector2(-0.36, -0.93), "run": true, "label": "西北林地 · 密林采木 / 林边麻丛采布"},
	{"t": 2.2, "pos": Vector2(29.5, -35.5), "move": Vector2(0.48, -0.88), "run": true, "label": "东北采石坑 · 乱石挖矿"},
	{"t": 2.0, "pos": Vector2(56.3, -17.2), "move": Vector2(-0.214, -0.977), "run": true, "label": "东侧加油站 · 搜刮据点（丧尸最多）"},
	{"t": 1.6, "pos": Vector2(49.0, -36.5), "move": Vector2(0.894, -0.447), "run": true, "label": "东出口 · 未开放（以后接新图）"},
	{"t": 2.2, "pos": Vector2(-9.6, -46.0), "move": Vector2(-0.21, -0.98), "run": true, "label": "北出口 · 断桥（以后接新图）"},
	{"t": 2.6, "pos": Vector2(-14.0, 51.4), "move": Vector2(1.0, 0.0), "run": true, "label": "南侧河岸 · 地图边界"},
]


func _run_mapsweep(delta: float) -> void:
	_ms_t += delta
	var t := _ms_t
	var total := 0.0
	var idx := 0
	while idx < MAPSWEEP_SHOTS.size() - 1 and t >= total + float(MAPSWEEP_SHOTS[idx]["t"]):
		total += float(MAPSWEEP_SHOTS[idx]["t"])
		idx += 1
	if idx != _ms_idx:
		_ms_idx = idx
		var s0: Dictionary = MAPSWEEP_SHOTS[idx]
		var mp: Vector2 = s0["pos"]
		player.global_position = Vector3(mp.x, 0.0, mp.y)
		player.reset_motion()
		player.demo_move = Vector3.ZERO
		_cam_pos = player.global_position + CAM_OFFSET
		pickup_fx_off()
		hud.title_alpha = 0.0
		hud.show_toast(String(s0["label"]))
	player.demo_control = true
	player.demo_crouch = false
	var mv: Vector2 = MAPSWEEP_SHOTS[idx]["move"]
	player.demo_move = Vector3(mv.x, 0.0, mv.y)
	player.demo_run = bool(MAPSWEEP_SHOTS[idx]["run"])


func pickup_fx_off() -> void:
	pass


# —— v0.66 整图俯视截图（--mapoverview）：正交俯拍，存 docs/map_v066_overview.png ——
func _setup_mapoverview() -> void:
	if _env != null:
		_env.ambient_light_color = Color(0.74, 0.80, 0.88)
		_env.ambient_light_energy = 1.30
		_env.fog_density = 0.0015
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.light_energy = 1.05
	var g := get_node_or_null("PostFX/Grade") as ColorRect
	if g != null and g.material is ShaderMaterial:
		var gm := g.material as ShaderMaterial
		gm.set_shader_parameter("tilt_strength", 0.0)
		gm.set_shader_parameter("vignette_strength", 0.0)
		gm.set_shader_parameter("grain", 0.0)
		gm.set_shader_parameter("bloom_strength", 0.15)
	if cam != null:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 132.0
		cam.near = 0.5
		cam.far = 200.0
		cam.global_position = Vector3(0.0, 90.0, -2.5)
		cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func _run_mapoverview(delta: float) -> void:
	_mo_t += delta
	if _mo_t > 0.5 and not _mo_saved:
		_mo_saved = true
		var img := get_viewport().get_texture().get_image()
		var out := ProjectSettings.globalize_path("res://docs/map_v066_overview.png")
		img.save_png(out)
		print("MAPOVERVIEW_SAVED ", out)


# 屋顶遮挡淡出：顶部往下看的镜头里，玩家走到屋顶南侧/走进屋时，屋顶与檐口渐变透明露出屋里
func _fade_box(parent: Node3D, size: Vector3, col: Color, pos: Vector3, rot: Vector3, bevel: float, rough: float, rect: Rect2) -> void:
	var mi := _pbox(parent, size, col, pos, rot, bevel, rough)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	_fade_roofs.append({"mi": mi, "mat": m, "rect": rect, "a": 1.0, "col": col})


func _update_roof_fade(delta: float) -> void:
	if _fade_roofs.is_empty() or player == null:
		return
	# 俯视角镜头在玩家南侧 +z 8m、高 9.8m：屋顶高度处挡在镜头与玩家之间的采样点约在玩家南侧 2.25m
	var sx := player.global_position.x
	var sz := player.global_position.z + 2.25
	for r in _fade_roofs:
		var rc: Rect2 = r["rect"]
		var hit: bool = sx > rc.position.x - 0.5 and sx < rc.end.x + 0.5 and sz > rc.position.y - 0.5 and sz < rc.end.y + 0.5
		var tgt := 0.06 if hit else 1.0
		var a: float = lerpf(float(r["a"]), tgt, 1.0 - exp(-9.0 * delta))
		r["a"] = a
		var m: StandardMaterial3D = r["mat"]
		var col: Color = r["col"]
		m.albedo_color = Color(col.r, col.g, col.b, a)
		var mi: MeshInstance3D = r["mi"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if a < 0.98 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# ———————————————— v0.67 UI 演示：主/副武器两格 + 采集共享攻击键（--uidemo） ————————————————
func _setup_uidemo() -> void:
	player.demo_control = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.global_position = Vector3(0.0, 0.0, 3.0)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.hp = player.MAX_HP
	player.hp_changed.emit(player.hp, player.MAX_HP)
	player.wep_slots = ["machete", "rifle"]
	player.wep_slot = 0
	player._auto_tool = ""
	for wk in player.weapon_dur.keys():
		player.weapon_dur[wk] = player.weapon_max_dur(String(wk))
	player.weapon_broken.clear()
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	_ud_step = 0
	_ud_t = 0.0
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.show_toast("① 主界面：右下主键=当前武器 UI（柴刀）；右侧圆键=切换武器（显示待切的步枪）")
	_cam_pos = player.global_position + CAM_OFFSET
	# 清理演示区（营地东南侧空地）原有树石/麻丛/丧尸，摆一棵树 + 一块矿
	for r in get_tree().get_nodes_in_group("resources"):
		if is_instance_valid(r) and (r as Node3D).global_position.distance_to(Vector3(0.5, 0.0, 0.5)) < 9.0:
			r.queue_free()
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z) and (z as Node3D).global_position.distance_to(Vector3(0.5, 0.0, 0.5)) < 30.0:
			z.queue_free()
	_spawn_tree(Vector3(-2.0, 0.0, -1.0), 9701, 1.0)
	_spawn_rock(Vector3(3.2, 0.0, -0.6), 9702, 1.0)


func _ud_tap_slot(i: int) -> void:
	# v0.83.2：底部武器两格已去掉，切到另一槽 = 真实点右侧「切换」圆键（player.toggle_weapon）
	if hud == null:
		return
	if player != null and player.wep_slot == i:
		return
	var c := hud._switch_btn_c()
	hud._touch_down(70 + i, c)
	hud._touch_up(70 + i)


func _ud_tap(pos: Vector2, id: int) -> void:
	if hud == null:
		return
	hud._touch_down(id, pos)
	hud._touch_up(id)


func _ud_steer(goal: Vector3, mag: float = 0.55) -> bool:
	var d := goal - player.global_position
	d.y = 0.0
	if d.length() < 0.10:
		hud.move_vec = Vector2.ZERO
		return true
	hud.move_vec = Vector2(d.x, d.z).normalized() * mag
	return false


func _run_uidemo(delta: float) -> void:
	_ud_t += delta
	match _ud_step:
		0:
			if _ud_t >= 0.7:
				_ud_step = 1
				_ud_t = 0.0
				_ud_tap_slot(1)
				hud.show_toast("② 点右侧「切换」圆键 → 切到副武器：主键变步枪 × 弹药，切换键显示柴刀")
		1:
			if _ud_t >= 1.1:
				_ud_step = 2
				_ud_t = 0.0
				_ud_tap_slot(0)
				hud.show_toast("再点「切换」圆键 → 换回柴刀")
		2:
			if _ud_t >= 0.9:
				_ud_step = 3
				_ud_t = 0.0
				hud.show_toast("③ 靠近树：不用换栏位，攻击键自动变「石斧 · 砍伐」")
		3:
			if _ud_steer(Vector3(-1.31, 0.0, 0.39)):
				_ud_step = 4
				_ud_t = 0.0
				hud.move_vec = Vector2.ZERO
		4:
			if _ud_t >= 0.9:
				_ud_step = 5
				_ud_t = 0.0
				hud._touch_down(71, hud._fire_c())
				hud.show_toast("④ 按住攻击键 → 自动换上石斧砍伐（键下是石斧耐久）")
		5:
			if _ud_t >= 0.6 and not has_meta("udp5"):
				set_meta("udp5", true)
				var gb5: Dictionary = player.gather_button_info()
				print("[UIDEMO] tree: held=%s auto=%s gathering=%s btn=%s/%s dur=%.0f" % [player.model.weapon_kind, player._auto_tool, str(player.gathering), String(gb5.get("kind", "")), String(gb5.get("action", "")), float(gb5.get("dur", 0.0))])
			if _ud_t >= 1.5:
				_ud_step = 6
				_ud_t = 0.0
				hud._touch_up(71)
		6:
			# 走离树（往南走），离开采集范围后工具自动换回柴刀
			var away := player.global_position - Vector3(-2.0, 0.0, -1.0)
			away.y = 0.0
			if away.length() < 2.6:
				_ud_steer(player.global_position + Vector3(0.55, 0.0, 0.84) * 2.0)
			else:
				hud.move_vec = Vector2.ZERO
				_ud_step = 7
				_ud_t = 0.0
				hud.show_toast("⑤ 走开 → 自动换回主武器柴刀（临时石斧收起）")
		7:
			if _ud_t >= 0.9:
				print("[UIDEMO] after_walk_away: held=%s auto=%s inv_wood=%d inv_stone=%d" % [player.model.weapon_kind, player._auto_tool, int(player.inv.get("wood", 0)), int(player.inv.get("stone", 0))])
				_ud_step = 8
				_ud_t = 0.0
				hud.show_toast("⑥ 靠近矿 → 攻击键自动变「石镐 · 挖矿」")
		8:
			if _ud_steer(Vector3(2.0, 0.0, 0.6)):
				_ud_step = 9
				_ud_t = 0.0
				hud.move_vec = Vector2.ZERO
		9:
			if _ud_t >= 0.9:
				_ud_step = 10
				_ud_t = 0.0
				hud._touch_down(72, hud._fire_c())
				hud.show_toast("⑦ 按住攻击键 → 自动换上石镐挖矿")
		10:
			if _ud_t >= 0.6 and not has_meta("udp10"):
				set_meta("udp10", true)
				var gb10: Dictionary = player.gather_button_info()
				print("[UIDEMO] rock: held=%s auto=%s gathering=%s btn=%s/%s dur=%.0f" % [player.model.weapon_kind, player._auto_tool, str(player.gathering), String(gb10.get("kind", "")), String(gb10.get("action", "")), float(gb10.get("dur", 0.0))])
			if _ud_t >= 1.4:
				_ud_step = 11
				_ud_t = 0.0
				hud._touch_up(72)
		11:
			var away2 := player.global_position - Vector3(3.2, 0.0, -0.6)
			away2.y = 0.0
			if away2.length() < 2.6:
				_ud_steer(player.global_position + Vector3(-0.6, 0.0, 0.8) * 2.0)
			else:
				hud.move_vec = Vector2.ZERO
				_ud_step = 12
				_ud_t = 0.0
				hud.show_toast("⑧ 走开 → 又换回柴刀")
		12:
			if _ud_t >= 0.5:
				_ud_step = 13
				_ud_t = 0.0
				_ud_tap(hud._bag_c(), 73)
		13:
			if _ud_t >= 0.5:
				_ud_step = 14
				_ud_t = 0.0
				_ud_tap(hud._bag_wep_open_rect().get_center(), 74)
				hud.show_toast("⑨ 背包右侧点「主副武器」/主副武器槽 → 弹武器选择浮层")
		14:
			if _ud_t >= 1.5:
				print("[UIDEMO] bag_tab=%d slots=%s" % [hud.bag_tab, str(player.wep_slots)])
				_ud_step = 15
				_ud_t = 0.0
				var uzi_row := int(hud.WEP_PICK_ORDER.find("uzi"))
				_ud_tap(hud._bag_wep_btn_rect(uzi_row, 1).get_center(), 75)
				hud.show_toast("把 UZI 装到「副」槽位")
		15:
			if _ud_t >= 1.3:
				_ud_step = 16
				_ud_t = 0.0
				_ud_tap(hud._bag_close_rect().get_center(), 76)
		16:
			if _ud_t >= 0.5:
				_ud_step = 17
				_ud_t = 0.0
				_ud_tap_slot(1)
				hud.show_toast("⑩ 点「副」格 → 掏出 UZI")
		17:
			if _ud_t >= 2.4:
				_ud_step = 18
				_ud_t = 0.0
				print("UIDEMO_RESULT slots=%s active_slot=%d held=%s auto_tool=%s hud_ok=true" % [str(player.wep_slots), player.wep_slot, player.model.weapon_kind, player._auto_tool])


# —————————————————— v0.73 穿戴装备：粗麻背心 / 粗麻短裤（--gear 无头测试 / --geardemo 俯视角 HUD 演示 / --gearshot 近景存图） ——————————————————

func _run_gear_test() -> void:
	for i in 4:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	_bd_clear_area(Vector3(0.0, 0.0, 2.0), 20.0)
	await get_tree().physics_frame
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.gear_on = {"vest": "", "shorts": ""}
	player.gear_owned = {"hemp_shorts": false, "hemp_vest": false}
	var m: Humanoid = player.model
	m.set_gear("vest", "")
	m.set_gear("shorts", "")
	# 1) 素体初始：白短裤可见、未穿戴
	var base_vis0 := true
	for mi in m._base_shorts_mis:
		if not is_instance_valid(mi) or not (mi as MeshInstance3D).visible:
			base_vis0 = false
	check.call("base_start_visible", base_vis0 and not m.is_gear_on("vest") and not m.is_gear_on("shorts"))
	# 2) 布料不足不能制作，不扣材料
	player.inv["cloth"] = 2
	check.call("cant_craft_leather_low", (not player.gear_can_craft("hemp_shorts")) and (not player.gear_craft("hemp_shorts")) and int(player.inv["cloth"]) == 2 and not bool(player.gear_owned["hemp_shorts"]))
	# 3) 制作短裤：扣 3 布料、自动穿上、素体白短裤隐藏、网格建立
	player.inv["cloth"] = 10
	var ok_s: bool = player.gear_craft("hemp_shorts")
	var nodes_s: int = (m._gear_nodes.get("shorts", []) as Array).size()
	var hidden := true
	for mi in m._base_shorts_mis:
		if (mi as MeshInstance3D).visible:
			hidden = false
	check.call("craft_shorts", ok_s and bool(player.gear_owned["hemp_shorts"]) and player.is_gear_on("hemp_shorts") and int(player.inv["cloth"]) == 7 and String(m.gear_worn["shorts"]) == "hemp_shorts" and hidden and nodes_s >= 12)
	# 4) 制作背心：扣 4 布料、自动穿上、网格建立
	var ok_v: bool = player.gear_craft("hemp_vest")
	var nodes_v: int = (m._gear_nodes.get("vest", []) as Array).size()
	check.call("craft_vest", ok_v and bool(player.gear_owned["hemp_vest"]) and player.is_gear_on("hemp_vest") and int(player.inv["cloth"]) == 10 - 3 - 4 + 0 and String(m.gear_worn["vest"]) == "hemp_vest" and nodes_v >= 14)
	# 5) 材质：装备网格用的是粗麻 ShaderMaterial（hemp_cloth.gdshader）
	var mat_ok := false
	for nn in (m._gear_nodes.get("vest", []) as Array):
		var mm = (nn as MeshInstance3D).material_override
		if mm is ShaderMaterial and (mm as ShaderMaterial).shader != null and String((mm as ShaderMaterial).shader.resource_path).ends_with("hemp_cloth.gdshader"):
			mat_ok = true
			break
	check.call("hemp_shader_mat", mat_ok)
	# 6) 已拥有不可重复制作、不扣材料
	player.inv["cloth"] = 10
	check.call("no_double_craft", (not player.gear_craft("hemp_vest")) and int(player.inv["cloth"]) == 10)
	# 7) 脱下背心：节点清空、未穿；短裤仍穿
	player.toggle_gear("hemp_vest")
	check.call("toggle_vest_off", (not player.is_gear_on("hemp_vest")) and String(m.gear_worn["vest"]) == "" and (m._gear_nodes.get("vest", []) as Array).is_empty() and player.is_gear_on("hemp_shorts"))
	# 8) 再穿上背心
	player.toggle_gear("hemp_vest")
	check.call("toggle_vest_on", player.is_gear_on("hemp_vest") and (m._gear_nodes["vest"] as Array).size() >= 14)
	# 9) 脱短裤：白短裤恢复可见、装备节点清空
	player.toggle_gear("hemp_shorts")
	var base_vis1 := true
	for mi in m._base_shorts_mis:
		if not (mi as MeshInstance3D).visible:
			base_vis1 = false
	check.call("toggle_shorts_off_base_back", (not player.is_gear_on("hemp_shorts")) and base_vis1 and (m._gear_nodes.get("shorts", []) as Array).is_empty())
	# 10) 再穿短裤：白短裤再次隐藏
	player.toggle_gear("hemp_shorts")
	var hidden2 := true
	for mi in m._base_shorts_mis:
		if (mi as MeshInstance3D).visible:
			hidden2 = false
	check.call("toggle_shorts_on_base_hidden", player.is_gear_on("hemp_shorts") and hidden2)
	# 11) 走跑若干帧：装备节点仍挂在对应关节下（随骨架动）、不报错
	m.equip_weapon("machete")
	player.demo_move = Vector3(0.0, 0.0, -1.0)
	for i in 30:
		await get_tree().physics_frame
	player.demo_move = Vector3.ZERO
	var still_parented := true
	for nn in (m._gear_nodes.get("vest", []) as Array):
		if not is_instance_valid(nn) or (nn as Node3D).get_parent() != m.torso:
			still_parented = false
	for nn in (m._gear_nodes.get("shorts", []) as Array):
		if not is_instance_valid(nn) or (nn as Node3D).get_parent() == null:
			still_parented = false
	check.call("gear_follows_rig", still_parented and player.is_gear_on("hemp_vest") and player.is_gear_on("hemp_shorts"))
	# 12) 真实 HUD 路径：打开背包 → 点第 4 页签 → 脱背心按钮 → 穿背心按钮
	player.gear_owned = {"hemp_shorts": true, "hemp_vest": true}
	hud.open_bag()
	var tab_ok: bool = hud.bag_tab == 0 and hud.bag_open
	hud._touch_down(882, hud._bag_gear_btn_rect(1).get_center())
	hud._touch_up(882)
	var off_ok: bool = not player.is_gear_on("hemp_vest")
	hud._touch_down(883, hud._bag_gear_btn_rect(1).get_center())
	hud._touch_up(883)
	check.call("hud_click_toggle_vest", tab_ok and off_ok and player.is_gear_on("hemp_vest"))
	hud.close_bag()
	# 13) v0.77 装备格子（8 槽）：护甲←粗麻背心、裤子←粗麻短裤、主/副武器跟 wep_slots 同步、其余 4 槽预留为空
	var snap: Dictionary = player.equip_snapshot()
	var slots_ok: bool = snap.size() == 8 and String(snap["armor"]) == "hemp_vest" and String(snap["pants"]) == "hemp_shorts" \
		and String(snap["weapon_main"]) == String(player.wep_slots[0]) and String(snap["weapon_sub"]) == String(player.wep_slots[1]) \
		and String(snap["helmet"]) == "" and String(snap["shoes"]) == "" and String(snap["bag"]) == "" and String(snap["accessory"]) == ""
	check.call("equip_slots_eight", slots_ok)
	# 14) 脱背心 ⇄ 护甲槽清空；穿回 ⇄ 回填中文名；穿脱时 _sync_equip_attrs 会按 GEAR_MODS 重算词条（不留手改残留）
	player.unequip_slot("vest")
	var armor_cleared: bool = player.equipped_in("armor") == "" and player.equip_item_name("armor") == ""
	player.equip_gear("hemp_vest")
	var armor_back: bool = player.equipped_in("armor") == "hemp_vest" and player.equip_item_name("armor") == "粗麻背心"
	player.attr_flat["move_speed"] = 99.0
	player.equip_gear("hemp_vest")
	check.call("equip_slots_toggle_and_sync", armor_cleared and armor_back and not player.attr_flat.has("move_speed"))
	# 15) HUD 8 格布局：头盔/护甲/鞋子/裤子 在左列，主武器/副武器/背包/挂饰 在右列，不重叠
	var lr: Rect2 = hud._bag_equip_slot_rect("helmet")
	var ar: Rect2 = hud._bag_equip_slot_rect("armor")
	var wr: Rect2 = hud._bag_equip_slot_rect("weapon_main")
	var gr: Rect2 = hud._bag_equip_slot_rect("accessory")
	check.call("equip_slots_layout", absf(lr.position.x - ar.position.x) < 0.5 and absf(ar.position.y - lr.position.y - 78.0) < 0.5 and wr.position.x > ar.position.x + ar.size.x and gr.position.y > wr.position.y and hud._bag_gear_btn_rect(1).has_point(ar.get_center() + Vector2(20.0, 15.0)))
	print("GEAR_RESULT pass=%d fail=%d items=%s" % [int(cnts["pass"]), int(cnts["fail"]), ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


func _run_bag_test() -> void:
	for i in 4:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	_bd_clear_area(Vector3(0.0, 0.0, 2.0), 20.0)
	await get_tree().physics_frame
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.gear_on = {"vest": "", "shorts": ""}
	player.gear_owned = {"hemp_shorts": false, "hemp_vest": false}
	player.model.set_gear("vest", "")
	player.model.set_gear("shorts", "")
	player.inv = {"wood": 0, "stone": 0, "crystal": 0, "cloth": 2, "parts": 3, "bandage": 2, "food": 1}
	player.bag_order = ["cloth", "parts", "bandage", "food"]
	player.model.reserve_ammo["ammo"] = 0
	hud.close_bag()

	# 1) v0.83 照《明日之后》实机：左 4 列 × 5 行 = 20 格，格位互不重叠、都在面板内、不压到右侧人物区
	var cap_ok: bool = Player3D.BAG_CAPACITY == 20
	var pr: Rect2 = hud._bag_panel_rect()
	var cells_ok := true
	var c0: Rect2 = hud._bag_cell_rect(0)
	var c1: Rect2 = hud._bag_cell_rect(1)
	var c4: Rect2 = hud._bag_cell_rect(4)
	if absf(c1.position.x - c0.position.x - 100.0) > 0.5 or absf(c4.position.y - c0.position.y - 100.0) > 0.5:
		cells_ok = false
	var cp: Rect2 = hud._bag_char_panel_rect()
	for i in Player3D.BAG_CAPACITY:
		var cr: Rect2 = hud._bag_cell_rect(i)
		if not pr.encloses(cr) or cr.intersects(cp):
			cells_ok = false
		for j in range(i + 1, Player3D.BAG_CAPACITY):
			if cr.intersects(hud._bag_cell_rect(j)):
				cells_ok = false
	check.call("cap20_grid_4x5_left", cap_ok and cells_ok)
	# 2) 右侧人物预览 + 8 装备槽几何：都在右区卡片内，预览不压槽位，底栏按钮在面板内
	var pv_ok: bool = hud._bag_pv_model != null and hud._bag_pv_vp != null and hud._bag_pv_model.hide_backpack
	var vr: Rect2 = hud._bag_preview_rect()
	var slots_geo := cp.encloses(vr)
	for sl in Player3D.EQUIP_SLOTS:
		var sr: Rect2 = hud._bag_equip_slot_rect(String(sl))
		if not cp.encloses(sr) or sr.intersects(vr):
			slots_geo = false
	var lr0: Rect2 = hud._bag_equip_slot_rect("helmet")
	var rr0: Rect2 = hud._bag_equip_slot_rect("weapon_main")
	if not (rr0.position.x > lr0.position.x + lr0.size.x):
		slots_geo = false
	var btns_ok: bool = pr.encloses(hud._bag_sort_rect()) and pr.encloses(hud._bag_filter_btn_rect()) and pr.encloses(hud._bag_cap_rect()) and pr.encloses(hud._bag_wep_open_rect()) and pr.encloses(hud._bag_attr_rect()) and not hud._bag_sort_rect().intersects(hud._bag_filter_btn_rect()) and not hud._bag_wep_open_rect().intersects(hud._bag_attr_rect())
	check.call("char_panel_slots_preview_geo", slots_geo and btns_ok)
	check.call("preview_subviewport_model", pv_ok)
	# 3) 条目：稀有矿/弹药/装备可入包并计入容量
	player.add_item("crystal", 2)
	player.model.reserve_ammo["ammo"] = 30
	player.gear_owned["hemp_vest"] = true
	player.equip_gear("hemp_vest")
	player.bag_order.append("hemp_vest")
	var es0: Array = player.bag_entries()
	var has_crystal := false
	var has_ammo := false
	var has_vest := false
	for e in es0:
		if String(e["id"]) == "crystal" and int(e["count"]) == 2:
			has_crystal = true
		if String(e["id"]) == "ammo" and int(e["count"]) == 30:
			has_ammo = true
		if String(e["id"]) == "hemp_vest" and bool(e["equipped"]):
			has_vest = true
	check.call("entries_crystal_ammo_gear", has_crystal and has_ammo and has_vest and es0.size() == 7 and player.bag_used_slots() == 7 and String(es0[0]["id"]) == "cloth")
	# 4) 开包：默认物品页、无浮层，自动选中首格（不弹详情）
	hud.open_bag()
	check.call("open_bag_default", hud.bag_open and hud.bag_tab == 0 and hud.bag_filter == 0 and hud.bag_sel == "cloth" and not hud.bag_detail_open and not hud.bag_filter_open and not hud.bag_wep_open)
	# 5) 筛选浮层：点「筛选」→ 浮层盖在格区；选耗材/材料/装备；切到装备后选中自动落到可见项
	hud._touch_down(300, hud._bag_filter_btn_rect().get_center())
	hud._touch_up(300)
	var f_open: bool = hud.bag_filter_open
	var fp: Rect2 = hud._bag_filter_popup_rect()
	var fp_geo: bool = fp == hud._bag_detail_rect()
	for fi in hud.BAG_FILTER_NAMES.size():
		var fr: Rect2 = hud._bag_filter_rect(fi)
		if not fp.encloses(fr):
			fp_geo = false
		for fj in range(fi + 1, hud.BAG_FILTER_NAMES.size()):
			if fr.intersects(hud._bag_filter_rect(fj)):
				fp_geo = false
	hud._touch_down(301, hud._bag_filter_rect(1).get_center())
	hud._touch_up(301)
	var vis_c: Array = hud._bag_visible_entries()
	var f_consume := hud.bag_filter == 1 and vis_c.size() == 3 and not hud.bag_filter_open
	for e in vis_c:
		if String(e["cat"]) != "consume":
			f_consume = false
	hud._touch_down(3002, hud._bag_filter_btn_rect().get_center())
	hud._touch_up(3002)
	hud._touch_down(302, hud._bag_filter_rect(2).get_center())
	hud._touch_up(302)
	var vis_m: Array = hud._bag_visible_entries()
	var f_mat := hud.bag_filter == 2 and vis_m.size() == 3
	for e in vis_m:
		if String(e["cat"]) != "material":
			f_mat = false
	hud._touch_down(3003, hud._bag_filter_btn_rect().get_center())
	hud._touch_up(3003)
	hud._touch_down(303, hud._bag_filter_rect(3).get_center())
	hud._touch_up(303)
	var vis_g: Array = hud._bag_visible_entries()
	check.call("filter_popup", f_open and fp_geo and f_consume and f_mat and vis_g.size() == 1 and String(vis_g[0]["id"]) == "hemp_vest" and hud.bag_sel == "hemp_vest")
	# 6) 点物品格 → 左格区弹详情浮层；点主按钮装备类「脱下 / 穿上」；点「返回」关浮层不收包
	hud._touch_down(304, hud._bag_cell_rect(0).get_center())
	hud._touch_up(304)
	var d_open: bool = hud.bag_detail_open and hud.bag_sel == "hemp_vest"
	var dc: Rect2 = hud._bag_detail_rect()
	var d_geo: bool = dc == hud._bag_grid_rect() and dc.encloses(hud._bag_detail_btn_rect(0)) and dc.encloses(hud._bag_detail_btn_rect(1)) and not hud._bag_detail_btn_rect(0).intersects(hud._bag_detail_btn_rect(1)) and dc.encloses(hud._bag_detail_close_rect())
	hud._touch_down(305, hud._bag_detail_btn_rect(0).get_center())
	hud._touch_up(305)
	var vest_off: bool = not player.is_gear_on("hemp_vest") and not bool(hud._bag_entry_by_id("hemp_vest")["equipped"])
	hud._touch_down(3061, hud._bag_detail_btn_rect(0).get_center())
	hud._touch_up(3061)
	var vest_on: bool = player.is_gear_on("hemp_vest") and bool(hud._bag_entry_by_id("hemp_vest")["equipped"])
	hud._touch_down(3062, hud._bag_detail_close_rect().get_center())
	hud._touch_up(3062)
	check.call("detail_popup_equip_toggle", d_open and d_geo and vest_off and vest_on and not hud.bag_detail_open and hud.bag_open)
	# 7) 回全部，点绷带格 → 点详情「使用」：收起面板并开始包扎
	hud._touch_down(3063, hud._bag_filter_btn_rect().get_center())
	hud._touch_up(3063)
	hud._touch_down(3064, hud._bag_filter_rect(0).get_center())
	hud._touch_up(3064)
	var bi_idx := -1
	var vis_all: Array = hud._bag_visible_entries()
	for i in vis_all.size():
		if String(vis_all[i]["id"]) == "bandage":
			bi_idx = i
	hud._touch_down(307, hud._bag_cell_rect(bi_idx).get_center())
	hud._touch_up(307)
	var sel_ok: bool = hud.bag_sel == "bandage" and hud.bag_detail_open
	player.hp = 50.0
	hud._touch_down(308, hud._bag_detail_btn_rect(0).get_center())
	hud._touch_up(308)
	check.call("select_cell_and_use", sel_ok and not hud.bag_open and player.heal_kind == "bandage")
	player.heal_kind = ""
	player.heal_t = 0.0
	# 8) 整理：乱序入手 → 点「物品整理」→ 耗材→材料→装备，同类品质高→低
	player.inv["wood"] = 4
	player.inv["stone"] = 3
	player.bag_order = ["hemp_vest", "wood", "crystal", "bandage", "cloth", "food", "parts", "stone", "ammo"]
	hud.open_bag()
	hud._touch_down(309, hud._bag_sort_rect().get_center())
	hud._touch_up(309)
	var es1: Array = player.bag_entries()
	var rank := {"consume": 0, "material": 1, "gear": 2}
	var sorted_ok: bool = es1.size() == 9
	for i in range(1, es1.size()):
		var pa := rank.get(String(es1[i - 1]["cat"]), 9) as int
		var pb := rank.get(String(es1[i]["cat"]), 9) as int
		if pa > pb or (pa == pb and int(es1[i - 1]["q"]) < int(es1[i]["q"])):
			sorted_ok = false
	check.call("sort_click", sorted_ok and String(es1[0]["id"]) == "ammo" and String(es1[es1.size() - 1]["id"]) == "hemp_vest")
	# 9) 详情丢弃：点木头格 → 详情里点两次「丢弃」才清空整格，容量 -1
	var widx := -1
	var vis_sorted: Array = hud._bag_visible_entries()
	for i in vis_sorted.size():
		if String(vis_sorted[i]["id"]) == "wood":
			widx = i
	var disc_btn: Vector2 = hud._bag_detail_btn_rect(1).get_center()
	hud._touch_down(310, hud._bag_cell_rect(widx).get_center())
	hud._touch_up(310)
	hud._touch_down(311, disc_btn)
	hud._touch_up(311)
	var armed_ok: bool = hud.bag_discard_arm == "wood" and int(player.inv["wood"]) == 4 and hud.bag_detail_open
	hud._touch_down(312, disc_btn)
	hud._touch_up(312)
	var after_ok: bool = int(player.inv["wood"]) == 0 and hud._bag_entry_by_id("wood").is_empty() and hud.bag_sel == "" and player.bag_used_slots() == 8
	check.call("discard_two_tap", armed_ok and after_ok and not hud.bag_detail_open)
	# 10) 装备不可丢弃；材料/耗材可丢
	check.call("gear_no_discard", not player.bag_discard("hemp_vest") and player.bag_item_count("hemp_vest") == 1)
	# 11) v0.83.1 用户口径「背包里面不能制作」：背包只有「物资」一页，无制作页/配方卡 API，点旧制作页签位置也不会进制作；
	#     制作能力本身仍在（工作台同源的 player.craft_recipe 正常出绷带）
	var no_craft_ui: bool = (not hud.has_method("_bag_recipes")) and (not hud.has_method("_bag_recipe_rect")) and (not hud.has_method("_bag_craft_btn_rect")) and (not hud.has_method("_draw_bag_craft_page")) and hud.bag_tab == 0
	var tab1_r: Rect2 = hud._bag_tab_rect(1)
	hud._touch_down(313, tab1_r.get_center())
	hud._touch_up(313)
	var still_no_craft: bool = hud.bag_tab == 0 and hud.bag_open and not hud.bag_wep_open and not hud.bag_detail_open
	player.inv["cloth"] = 4
	var band_before: int = int(player.inv["bandage"])
	var craft_ok: bool = player.craft_recipe("bandage") and int(player.inv["bandage"]) == band_before + 1 and int(player.inv["cloth"]) == 2
	check.call("no_crafting_in_bag", no_craft_ui and still_no_craft and craft_ok)
	# 12) 装备槽按钮穿脱 + 主副武器浮层（点底栏 / 点主武器槽 / 点「副」换 UZI / 返回）
	var t0_ok: bool = hud.bag_tab == 0
	hud._touch_down(317, hud._bag_gear_btn_rect(1).get_center())
	hud._touch_up(317)
	var off2: bool = not player.is_gear_on("hemp_vest")
	hud._touch_down(318, hud._bag_gear_btn_rect(1).get_center())
	hud._touch_up(318)
	var on2: bool = player.is_gear_on("hemp_vest")
	check.call("slot_gear_btn_toggle", t0_ok and off2 and on2)
	hud._touch_down(319, hud._bag_wep_open_rect().get_center())
	hud._touch_up(319)
	var wopen_ok: bool = hud.bag_wep_open
	var wpp: Rect2 = hud._bag_wep_popup_rect()
	var wgeo: bool = pr.encloses(wpp)
	var uzi_row := int(hud.WEP_PICK_ORDER.find("uzi"))
	for wi in hud.WEP_PICK_ORDER.size():
		var wr: Rect2 = hud._bag_wep_row_rect(wi)
		if not wpp.encloses(wr) or not wr.encloses(hud._bag_wep_btn_rect(wi, 0)) or not wr.encloses(hud._bag_wep_btn_rect(wi, 1)):
			wgeo = false
		if hud._bag_wep_btn_rect(wi, 0).intersects(hud._bag_wep_btn_rect(wi, 1)):
			wgeo = false
	hud._touch_down(320, hud._bag_wep_btn_rect(uzi_row, 1).get_center())
	hud._touch_up(320)
	var uzi_ok: bool = not hud.bag_wep_open and String(player.wep_slots[1]) == "uzi"
	hud._touch_down(321, hud._bag_equip_slot_rect("weapon_main").get_center())
	hud._touch_up(321)
	var slot_open: bool = hud.bag_wep_open and hud.bag_wep_slot == 0
	hud._touch_down(322, hud._bag_wep_close_rect().get_center())
	hud._touch_up(322)
	check.call("weapon_popup_flow", wopen_ok and wgeo and uzi_ok and slot_open and not hud.bag_wep_open)
	# 13) 人物预览同步：穿背心 → 预览模型也穿背心；脱下 → 同步清空
	hud._bag_preview_sync()
	var pv_on: bool = String(hud._bag_pv_model.gear_worn.get("vest", "")) == "hemp_vest"
	player.toggle_gear("hemp_vest")
	hud._bag_preview_sync()
	var pv_off: bool = String(hud._bag_pv_model.gear_worn.get("vest", "")) == ""
	player.toggle_gear("hemp_vest")
	hud._bag_preview_sync()
	check.call("preview_sync_gear", pv_on and pv_off and String(hud._bag_pv_model.gear_worn.get("vest", "")) == "hemp_vest")
	hud.close_bag()
	print("BAG_RESULT pass=%d fail=%d items=%s" % [int(cnts["pass"]), int(cnts["fail"]), ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


func _bag_demo_cell(id: String) -> Vector2:
	for i in hud._bag_visible_entries().size():
		if String(hud._bag_visible_entries()[i]["id"]) == id:
			return hud._bag_cell_rect(i).get_center()
	return Vector2(-1.0, -1.0)


func _setup_bagdemo() -> void:
	player.demo_control = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(0.0, 0.0, 3.0)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.hp = 62.0
	player.hp_changed.emit(player.hp, player.MAX_HP)
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	player.gear_owned = {"hemp_shorts": true, "hemp_vest": true}
	player.gear_on = {"vest": "hemp_vest", "shorts": "hemp_shorts"}
	player.model.set_gear("vest", "hemp_vest")
	player.model.set_gear("shorts", "hemp_shorts")
	player.inv = {"wood": 4, "stone": 3, "crystal": 1, "cloth": 4, "parts": 6, "bandage": 2, "food": 1}
	player.model.reserve_ammo["ammo"] = 48
	player.bag_order = ["wood", "cloth", "parts", "crystal", "stone", "bandage", "food", "ammo", "hemp_shorts", "hemp_vest"]
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.close_bag()
		hud.bag_tab = 0
		hud.show_toast("v0.83 背包（照《明日之后》实机）：左 4 列物品格 · 右人物与装备槽")
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()


func _setup_bagshot() -> void:
	_setup_bagdemo()
	hud.open_bag()
	hud.bag_sel = "hemp_vest"
	hud.bag_detail_open = true
	_bagshot_step = 0
	_bagshot_t = 0.0


func _setup_hudshot() -> void:
	# v0.83.2 主界面 HUD 静态抽帧：默认柴刀 → 点右侧切换键到副武器步枪 → 再切回柴刀；另抽靠近树时主键自动变石斧/砍伐
	player.demo_control = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.global_position = Vector3(0.0, 0.0, 3.0)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.hp = player.MAX_HP
	player.hp_changed.emit(player.hp, player.MAX_HP)
	player.satiety = 74.0
	player.health_val = 88.0
	player.prof_exp = {"combat": 180, "craft": 65, "gather": 240}
	player.wep_slots = ["machete", "uzi"]
	player.wep_slot = 0
	player._auto_tool = ""
	for wk in player.weapon_dur.keys():
		player.weapon_dur[wk] = player.weapon_max_dur(String(wk))
	player.weapon_broken.clear()
	player.model.reserve_ammo["ammo"] = 48
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	_hudshot_step = 0
	_hudshot_t = 0.0
	_hudshot_done = false
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.show_toast("① 主界面：背包在左下角 · 右下主键 = 当前武器 UI（柴刀）· 攻击键旁「切换」圆键 = 换主/副武器（UZI）")
	_cam_pos = player.global_position + CAM_OFFSET
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z) and (z as Node3D).global_position.distance_to(Vector3(0.5, 0.0, 0.5)) < 30.0:
			z.queue_free()


func _run_hudshot(delta: float) -> void:
	_hudshot_t += delta
	match _hudshot_step:
		0:
			if _hudshot_t >= 1.6:
				_hudshot_t = 0.0
				_hudshot_step = 1
				_ud_tap(hud._switch_btn_c(), 431)
				hud.show_toast("② 点攻击键旁的「切换」圆键 → 主键变当前枪械 UI（UZI · 开火 · 弹匣/备弹），切换键显示柴刀")
		1:
			if _hudshot_t >= 1.6:
				_hudshot_t = 0.0
				_hudshot_step = 2
				_ud_tap(hud._switch_btn_c(), 432)
				hud.show_toast("③ 再点「切换」圆键 → 切回柴刀；底部不再有主/副武器两格与「换」键，主界面无「属性」圆钮")
		2:
			if _hudshot_t >= 1.6:
				_hudshot_t = 0.0
				_hudshot_step = 3
				hud.show_toast("④ 左上角照《地球末日生存》：无头像、只一条血条 + 右侧罐头/数字（饱食度）· 十字/数字（健康值）；小地图去掉营地圆圈")
		3:
			if _hudshot_t >= 1.4 and not _hudshot_done:
				_hudshot_done = true
				print("HUD_SHOT_DONE")


func _run_bagshot(delta: float) -> void:
	_bagshot_t += delta
	match _bagshot_step:
		0:
			if _bagshot_t >= 1.6:
				_bagshot_t = 0.0
				_bagshot_step = 1
				hud.bag_detail_open = false
				hud.bag_wep_open = true
				hud.bag_wep_slot = 0
		1:
			if _bagshot_t >= 1.6:
				_bagshot_t = 0.0
				_bagshot_step = 2
				hud.bag_wep_open = false
				hud.bag_sel = "food"
				hud.bag_detail_open = true
		2:
			if _bagshot_t >= 1.6:
				_bagshot_t = 0.0
				_bagshot_step = 3
				hud.bag_detail_open = false
				hud.bag_filter_open = true
		3:
			if _bagshot_t >= 1.6 and not _bagdemo_done:
				_bagdemo_done = true
				print("BAG_SHOT_DONE")


func _run_bagdemo(delta: float) -> void:
	_bagdemo_t += delta
	match _bagdemo_step:
		0:
			if _bagdemo_t >= 0.8:
				_bagdemo_t = 0.0
				_bagdemo_step = 1
				_ud_tap(hud._bag_c(), 401)
				hud.show_toast("① 开背包：左 4 列×5 行物品格 · 顶部「道具/制作」页签 · 左下整理/筛选/容量")
		1:
			if _bagdemo_t >= 1.5:
				_bagdemo_t = 0.0
				_bagdemo_step = 2
				_ud_tap(_bag_demo_cell("bandage"), 402)
				hud.show_toast("② 点物品格 → 左侧弹详情浮层（大图标 / 品质色名称 / 描述 / 使用·丢弃）")
		2:
			if _bagdemo_t >= 1.5:
				_bagdemo_t = 0.0
				_bagdemo_step = 3
				_ud_tap(hud._bag_detail_btn_rect(0).get_center(), 403)
				hud.show_toast("③ 点「使用」：面板自动收起，读条 3.0s 包扎回血 +40")
		3:
			if _bagdemo_t >= 3.5:
				_bagdemo_t = 0.0
				_bagdemo_step = 4
				_ud_tap(hud._bag_c(), 404)
				hud.show_toast("④ 回血完成再开包：绷带 ×2→×1，容量实时更新 · 右侧实时主角穿着粗麻套装")
		4:
			if _bagdemo_t >= 1.4:
				_bagdemo_t = 0.0
				_bagdemo_step = 5
				_ud_tap(hud._bag_filter_btn_rect().get_center(), 405)
				hud.show_toast("⑤ 点左下「筛选」：在格区上弹分类浮层（全部 / 耗材 / 材料 / 装备）")
		5:
			if _bagdemo_t >= 1.4:
				_bagdemo_t = 0.0
				_bagdemo_step = 6
				_ud_tap(hud._bag_filter_rect(1).get_center(), 406)
				hud.show_toast("⑥ 选「耗材」：只剩绷带 / 罐头 / 通用弹药（弹药不分枪型）")
		6:
			if _bagdemo_t >= 1.45:
				_bagdemo_t = 0.0
				_bagdemo_step = 7
				_ud_tap(hud._bag_filter_btn_rect().get_center(), 407)
				_ud_tap(hud._bag_filter_rect(3).get_center(), 408)
				hud.show_toast("⑦ 再筛选「装备」：粗麻短裤 / 粗麻背心（左上绿色「已装备」标）")
		7:
			if _bagdemo_t >= 1.45:
				_bagdemo_t = 0.0
				_bagdemo_step = 8
				_ud_tap(_bag_demo_cell("hemp_vest"), 409)
				hud.show_toast("⑧ 点粗麻背心：详情浮层显示「从装备栏脱下」")
		8:
			if _bagdemo_t >= 1.45:
				_bagdemo_t = 0.0
				_bagdemo_step = 9
				_ud_tap(hud._bag_detail_btn_rect(0).get_center(), 410)
				hud.show_toast("⑨ 点「脱下」：右侧人物预览实时脱掉背心，护甲槽变「未穿」")
		9:
			if _bagdemo_t >= 1.45:
				_bagdemo_t = 0.0
				_bagdemo_step = 10
				_ud_tap(hud._bag_detail_btn_rect(0).get_center(), 411)
				hud.show_toast("⑩ 再点「穿上」：预览模型又把粗麻背心穿回去")
		10:
			if _bagdemo_t >= 1.45:
				_bagdemo_t = 0.0
				_bagdemo_step = 11
				_ud_tap(hud._bag_detail_close_rect().get_center(), 412)
				_ud_tap(hud._bag_filter_btn_rect().get_center(), 413)
				_ud_tap(hud._bag_filter_rect(0).get_center(), 414)
				hud.show_toast("⑪ 点「返回」收浮层，筛选回「全部」")
		11:
			if _bagdemo_t >= 1.5:
				_bagdemo_t = 0.0
				_bagdemo_step = 12
				_ud_tap(hud._bag_sort_rect().get_center(), 415)
				hud.show_toast("⑫ 点「物品整理」：耗材 → 材料 → 装备，同类按品质高→低重排")
		12:
			if _bagdemo_t >= 1.5:
				_bagdemo_t = 0.0
				_bagdemo_step = 13
				_ud_tap(_bag_demo_cell("wood"), 416)
				hud.show_toast("⑬ 点木材：详情浮层里只能丢弃，不可直接使用")
		13:
			if _bagdemo_t >= 1.4:
				_bagdemo_t = 0.0
				_bagdemo_step = 14
				_ud_tap(hud._bag_detail_btn_rect(1).get_center(), 417)
				hud.show_toast("⑭ 第一次点「丢弃」：变红二次确认（2.5 秒内再点才生效）")
		14:
			if _bagdemo_t >= 1.4:
				_bagdemo_t = 0.0
				_bagdemo_step = 15
				_ud_tap(hud._bag_detail_btn_rect(1).get_center(), 418)
				hud.show_toast("⑮ 再点一次确认：木材整格清空，容量 -1")
		15:
			if _bagdemo_t >= 1.45:
				_bagdemo_t = 0.0
				_bagdemo_step = 16
				_ud_tap(hud._bag_equip_slot_rect("weapon_main").get_center(), 421)
				hud.show_toast("⑯ 点右侧主武器槽 → 弹武器选择浮层（任意武器装到主/副）")
		16:
			if _bagdemo_t >= 1.6:
				_bagdemo_t = 0.0
				_bagdemo_step = 17
				var uzi_row := int(hud.WEP_PICK_ORDER.find("uzi"))
				_ud_tap(hud._bag_wep_btn_rect(uzi_row, 1).get_center(), 422)
				hud.show_toast("⑰ 点 UZI 的「副」：装到副武器槽，浮层收起，副武器槽显示 UZI")
		17:
			if _bagdemo_t >= 1.6:
				_bagdemo_t = 0.0
				_bagdemo_step = 18
				_ud_tap(hud._bag_close_rect().get_center(), 423)
				hud.show_toast("v0.83 背包：左格位 + 点格子弹详情/筛选浮层 · 右实时人物与 8 装备槽 · 主副武器浮层（背包不制作，制作去工作台）")
		18:
			if _bagdemo_t >= 1.4 and not _bagdemo_done:
				_bagdemo_done = true
				print("BAG_DEMO_RESULT open=%s wood=%d bandage=%d hemps=%s hp=%.0f used=%d slots=%s" % [str(hud.bag_open), int(player.inv["wood"]), int(player.inv["bandage"]), str(player.is_gear_on("hemp_vest")), player.hp, player.bag_used_slots(), str(player.wep_slots)])


func _setup_geardemo() -> void:
	player.demo_control = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(0.0, 0.0, 3.0)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.hp = player.MAX_HP
	player.hp_changed.emit(player.hp, player.MAX_HP)
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	# 重置为素体（白短裤 + 裸上身）
	player.gear_on = {"vest": "", "shorts": ""}
	player.gear_owned = {"hemp_shorts": false, "hemp_vest": false}
	player.model.set_gear("vest", "")
	player.model.set_gear("shorts", "")
	player.inv["cloth"] = 8
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.close_bag()
		hud.bag_tab = 0
		hud.show_toast("v0.73 穿戴装备：粗麻短裤 + 粗麻背心（采麻布手缝）")
	# 清理演示区（营地空地）并摆两丛麻
	for r in get_tree().get_nodes_in_group("resources"):
		if is_instance_valid(r) and (r as Node3D).global_position.distance_to(Vector3(0.0, 0.0, 0.0)) < 14.0:
			r.queue_free()
	var keep_t := []
	for t in _trees:
		if t != null and is_instance_valid(t):
			keep_t.append(t)
	_trees.clear()
	for t in keep_t:
		_trees.append(t)
	for cr in _crates.duplicate():
		if cr != null and is_instance_valid(cr) and (cr as Node3D).global_position.distance_to(Vector3(0.0, 0.0, 0.0)) < 14.0:
			_crates.erase(cr)
			cr.queue_free()
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	_spawn_hemp(Vector3(0.0, 0.0, -1.95), 9401, 1.0)
	_spawn_hemp(Vector3(1.25, 0.0, -1.95), 9402, 1.0)
	_cam_pos = player.global_position + CAM_OFFSET
	_gear_step = 0
	_gear_t = 0.0
	_gear_done = false


func _run_geardemo(delta: float) -> void:
	_gear_t += delta
	match _gear_step:
		0:
			if _gear_t >= 1.0:
				_gear_step = 1
				_gear_t = 0.0
				_ud_tap(hud._bag_c(), 201)
				hud.show_toast("① 素体（白短裤 + 裸上身）→ 打开背包，右侧 8 个装备槽（护甲 / 裤子）")
		1:
			if _gear_t >= 0.6:
				_gear_step = 2
				_gear_t = 0.0
				_ud_tap(hud._bag_tab_rect(0).get_center(), 202)
				hud.show_toast("② 右侧装备槽：粗麻短裤 布×3 · 粗麻背心 布×4，人物预览实时同步")
		2:
			if _gear_t >= 1.5:
				_gear_step = 3
				_gear_t = 0.0
				_ud_tap(hud._bag_gear_btn_rect(0).get_center(), 203)
				hud.show_toast("③ 点「制作 布×3」→ 缝好粗麻短裤并自动穿上（盖住素体白短裤）")
		3:
			if _gear_t >= 1.9:
				_gear_step = 4
				_gear_t = 0.0
				_ud_tap(hud._bag_gear_btn_rect(1).get_center(), 204)
				hud.show_toast("④ 点「制作 布×4」→ 缝好粗麻背心并自动穿上（麻绳腰带 + 侧缝绑绳）")
		4:
			if _gear_t >= 2.1:
				print("[GEARDEMO] crafted: cloth=%d vest=%s shorts=%s" % [int(player.inv.get("cloth", 0)), String(player.gear_on["vest"]), String(player.gear_on["shorts"])])
				_gear_step = 5
				_gear_t = 0.0
				_ud_tap(hud._bag_close_rect().get_center(), 205)
				hud.show_toast("⑤ 关背包：粗麻背心 + 粗麻短裤已穿好 → 走动 / 弯腰采麻看贴身")
		5:
			if _gear_t >= 0.7:
				_gear_step = 6
				_gear_t = 0.0
		6:
			if _ud_steer(Vector3(0.0, 0.0, -1.0), 0.62):
				hud.move_vec = Vector2.ZERO
				_gear_step = 7
				_gear_t = 0.0
				hud._touch_down(206, hud._fire_c())
				hud.show_toast("⑥ 穿着粗麻装采麻：背心随躯干俯身、短裤跟着腿（粗麻须条垂在裤脚）")
		7:
			if _gear_t >= 3.45:
				hud._touch_up(206)
				hud.move_vec = Vector2.ZERO
				hud.show_toast("⑦ 采完麻 → 回背包试「脱下 / 穿上」")
				_gear_step = 8
				_gear_t = 0.0
		8:
			if _gear_t >= 0.5:
				_gear_step = 9
				_gear_t = 0.0
				_ud_tap(hud._bag_c(), 207)
		9:
			if _gear_t >= 0.5:
				_gear_step = 10
				_gear_t = 0.0
				_ud_tap(hud._bag_tab_rect(0).get_center(), 208)
				hud.show_toast("⑧ 已拥有可随时穿脱：先点背心「脱下」→ 露出素体上身")
		10:
			if _gear_t >= 0.9:
				_gear_step = 11
				_gear_t = 0.0
				_ud_tap(hud._bag_gear_btn_rect(1).get_center(), 209)
				hud.show_toast("⑨ 脱掉背心 → 上身回到素体（粗麻短裤仍穿着）")
		11:
			if _gear_t >= 0.8:
				_gear_step = 12
				_gear_t = 0.0
				_ud_tap(hud._bag_close_rect().get_center(), 210)
		12:
			if _gear_t >= 1.9:
				_gear_step = 13
				_gear_t = 0.0
				_ud_tap(hud._bag_c(), 211)
				hud.show_toast("⑩ 脱掉背心的样子：素体上身 + 粗麻短裤 → 回背包再穿回背心")
		13:
			if _gear_t >= 0.5:
				_gear_step = 14
				_gear_t = 0.0
				_ud_tap(hud._bag_tab_rect(0).get_center(), 212)
		14:
			if _gear_t >= 0.8:
				_gear_step = 15
				_gear_t = 0.0
				_ud_tap(hud._bag_gear_btn_rect(1).get_center(), 213)
				hud.show_toast("⑪ 点背心「穿上」→ 粗麻背心罩回躯干")
		15:
			if _gear_t >= 0.8:
				_gear_step = 16
				_gear_t = 0.0
				_ud_tap(hud._bag_close_rect().get_center(), 214)
				hud.show_toast("v0.73 粗麻背心 + 粗麻短裤：可制作 / 可穿脱 / 贴身跟骨")
		16:
			if _gear_t >= 1.5 and not _gear_done:
				_gear_done = true
				print("GEAR_DEMO_RESULT vest=%s shorts=%s owned_vest=%s owned_shorts=%s cloth=%d" % [String(player.gear_on["vest"]), String(player.gear_on["shorts"]), str(bool(player.gear_owned["hemp_vest"])), str(bool(player.gear_owned["hemp_shorts"])), int(player.inv.get("cloth", 0))])


func _setup_gearshot() -> void:
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(0.0, 0.0, 20.0)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z) and (z as Node3D).global_position.distance_to(player.global_position) < 20.0:
			z.queue_free()
	player.inv["cloth"] = 12
	player.gear_owned = {"hemp_shorts": false, "hemp_vest": false}
	player.gear_on = {"vest": "", "shorts": ""}
	player.model.set_gear("vest", "")
	player.model.set_gear("shorts", "")
	player.gear_craft("hemp_shorts")
	player.gear_craft("hemp_vest")
	if hud != null:
		hud.visible = false
	_gs_t = 0.0
	_gs_shots = [
		[Vector3(0.55, 1.38, -2.30), Vector3(0.0, 1.00, 0.0)],
		[Vector3(-2.45, 1.30, -0.35), Vector3(0.0, 1.00, 0.0)],
		[Vector3(0.50, 1.40, 2.35), Vector3(0.0, 1.00, 0.0)],
		[Vector3(0.42, 1.52, -1.30), Vector3(0.0, 1.30, 0.0)],
		[Vector3(0.40, 1.02, -1.32), Vector3(0.0, 0.90, 0.0)],
		[Vector3(-0.95, 1.38, 1.65), Vector3(0.0, 1.05, 0.0)],
	]
	gs_portrait = "--portrait" in OS.get_cmdline_user_args()
	if gs_portrait:
		# v0.83.6 头像贴图：正脸头肩近景（单机位，约 0.8s 后存 /tmp/gear_shot_0.png）
		_gs_shots = [
			[Vector3(0.18, 1.72, -1.02), Vector3(0.0, 1.61, 0.0)],
		]


func _run_gearshot(delta: float) -> void:
	_gs_t += delta
	var dur := 1.05
	var idx := mini(int(_gs_t / dur), _gs_shots.size() - 1)
	var local_t := fmod(_gs_t, dur)
	if local_t >= 0.80 and not has_meta("gs_shot_%d" % idx):
		set_meta("gs_shot_%d" % idx, true)
		var img := get_viewport().get_texture().get_image()
		if img != null:
			var outp := "/tmp/gear_shot_%d.png" % idx
			img.save_png(outp)
			print("GEARSHOT_SAVED ", outp)


func _run_gearshot_cam(_delta: float) -> void:
	if _gs_shots.is_empty():
		return
	var idx := mini(int(_gs_t / 1.05), _gs_shots.size() - 1)
	var cu := player.global_position
	var off: Vector3 = _gs_shots[idx][0]
	var look: Vector3 = _gs_shots[idx][1]
	cam.global_position = cu + off
	cam.look_at(cu + look, Vector3.UP)
	cam.h_offset = 0.0
	cam.v_offset = 0.0


# —————————————————— v0.74 采麻进度条连续走条 + 采麻动作相位对齐（--gatherbar 无头测试） ——————————————————
func _run_gatherbar_test() -> void:
	for i in 4:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	_bd_clear_area(Vector3(0.0, 0.0, 2.0), 20.0)
	await get_tree().physics_frame
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	for wk in player.weapon_dur.keys():
		player.weapon_dur[wk] = player.weapon_max_dur(String(wk))
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	var hemp := _spawn_hemp(Vector3(0.0, 0.0, -1.1), 9501, 1.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var dt := 1.0 / 60.0
	var live_frames := 0
	var stall := 0
	var non_mono := 0
	var max_step := 0.0
	var prev_pd := -1.0
	var last_eff := 0.0
	var hit_phases: Array = []
	var end_pd := 0.0
	var gather_started: bool = false
	player.try_attack()
	gather_started = player.gathering
	for i in 420:
		await get_tree().physics_frame
		var pd: float = hemp.progress_display()
		if hemp.eff_hits > last_eff + 0.001:
			last_eff = hemp.eff_hits
			hit_phases.append(snappedf(player.model.pluck_phase / Player3D.PLUCK_DUR, 0.01))
		if hemp.dead or not player.gathering:
			end_pd = pd
			break
		if pd > 0.0001:
			if prev_pd >= 0.0:
				live_frames += 1
				var d := pd - prev_pd
				if d < 0.001:
					stall += 1
				if d < -0.0005:
					non_mono += 1
				max_step = maxf(max_step, d)
			prev_pd = pd
	var hemp_secs := float(live_frames) * dt
	check.call("gather_started", gather_started and live_frames > 100)
	check.call("hemp_three_plucks_fixed", hit_phases.size() == 3 and hemp.dead)
	var ph_ok := hit_phases.size() == 3
	for hp in hit_phases:
		if absf(float(hp) - 0.56) > 0.06:
			ph_ok = false
	check.call("pluck_hit_at_phase_056", ph_ok)
	# 固定 ≈3.0s 一次采完（全程连续匀速、中间没有停顿帧、没有节点跳变、结束时刚好走满）
	check.call("hemp_fixed_3s", absf(hemp_secs - 3.0) <= 0.10)
	check.call("bar_no_stall_no_jump", stall == 0 and non_mono == 0 and max_step < 0.05)
	check.call("bar_full_at_end", end_pd >= 2.98)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check.call("pluck_phase_released", player.model.pluck_phase < -0.5 and not player.model.pluck_active)
	# 树：5 刀固定，连续过程 ≈4.56s（5 记×1.0s，末刀命中在 0.56 相位），进度条同样不停顿
	var tree := _spawn_tree(Vector3(3.0, 0.0, -1.4), 9601, 1.0)
	player.global_position = Vector3(2.2, 0.0, -1.4)
	player.yaw = PI * 0.5
	player.rotation.y = player.yaw
	player.facing = Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
	await get_tree().physics_frame
	player.try_attack()
	var t_live := 0
	var t_stall := 0
	var t_non_mono := 0
	var t_max_step := 0.0
	var t_prev := -1.0
	var t_hits := 0
	var t_last_eff := 0.0
	var t_end_pd := 0.0
	for i in 900:
		await get_tree().physics_frame
		var pd2: float = tree.progress_display()
		if tree.eff_hits > t_last_eff + 0.001:
			t_last_eff = tree.eff_hits
			t_hits += 1
		if tree.dead or not player.gathering:
			t_end_pd = pd2
			break
		if pd2 > 0.0001:
			if t_prev >= 0.0:
				t_live += 1
				var d2 := pd2 - t_prev
				if d2 < 0.0005:
					t_stall += 1
				if d2 < -0.0005:
					t_non_mono += 1
				t_max_step = maxf(t_max_step, d2)
			t_prev = pd2
	var tree_secs := float(t_live) * dt
	check.call("tree_five_hits_fixed", t_hits == 5 and tree.dead)
	check.call("tree_continuous_456s", absf(tree_secs - 4.56) <= 0.15)
	check.call("tree_bar_no_stall", t_stall == 0 and t_non_mono == 0 and t_max_step < 0.05 and t_end_pd >= 4.98)
	print("GATHERBAR_RESULT pass=%d fail=%d hemp_frames=%d(%.2fs) tree_frames=%d(%.2fs) hit_phases=%s items=%s" % [int(cnts["pass"]), int(cnts["fail"]), live_frames, hemp_secs, t_live, tree_secs, str(hit_phases), ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


# —————————————————— v0.75 连续固定时长采集 俯视角 HUD 演示（--gatherbardemo，约 6.5s） ——————————————————
func _setup_gatherbardemo() -> void:
	player.demo_control = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(0.0, 0.0, 0.15)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.hp = player.MAX_HP
	player.hp_changed.emit(player.hp, player.MAX_HP)
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.close_bag()
		hud.show_toast("v0.75 采麻：连续固定时长 ≈3.0s，进度条全程匀速走满（中途不停顿）")
	for r in get_tree().get_nodes_in_group("resources"):
		if is_instance_valid(r) and (r as Node3D).global_position.distance_to(Vector3(0.0, 0.0, 0.0)) < 12.0:
			r.queue_free()
	var keep_t := []
	for t in _trees:
		if t != null and is_instance_valid(t):
			keep_t.append(t)
	_trees.clear()
	for t in keep_t:
		_trees.append(t)
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	_spawn_hemp(Vector3(0.0, 0.0, -0.73), 9701, 1.0)
	_spawn_hemp(Vector3(1.55, 0.0, -0.73), 9702, 1.0)
	_cam_pos = player.global_position + CAM_OFFSET
	_gb_t = 0.0
	_gb_step = 0


func _run_gatherbardemo(delta: float) -> void:
	_gb_t += delta
	match _gb_step:
		0:
			if _gb_t >= 0.8:
				_gb_step = 1
				_gb_t = 0.0
				hud._touch_down(301, hud._fire_c())
				hud.show_toast("① 按住「采麻」：进度条从 0 开始全程匀速直线走满，中间不停、不顿、不跳格")
		1:
			if _gb_t >= 3.45:
				hud._touch_up(301)
				hud.move_vec = Vector2.ZERO
				_gb_step = 2
				_gb_t = 0.0
				hud.show_toast("② 固定 3 次拔采连续拔完一丛麻（≈3.0s）→ 掉布料；拔出瞬间 = 命中/碎屑/走满 同一帧")
		2:
			if _gb_t >= 2.0:
				_gb_step = 3
				_gb_t = 0.0
				hud.show_toast("v0.75 采集是连续固定时长过程：麻 3 记×1.17s≈3.0s · 树/矿 5 刀×1.0s≈4.56s")
		3:
			pass


# —————————————————— v0.76 人物属性（从 2D 版搬来的 8 大类属性总表 + 面板）无头测试 ——————————————————
func _run_attr_test() -> void:
	for i in 6:
		await get_tree().physics_frame
	if hud == null or player == null:
		print("ATTR_RESULT fail=1 items=no_hud_or_player")
		get_tree().quit(1)
		return
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	var ATTRS = load("res://scripts/attrs.gd")
	# 1) 8 大类齐全、id 唯一、行数与原表一致
	var cat_names: Array = []
	var total_rows := 0
	var ids := {}
	var dup := 0
	for ci in ATTRS.CATS.size():
		cat_names.append(String(ATTRS.CATS[ci]["name"]))
		for r in ATTRS.rows_of(ci):
			total_rows += 1
			var rid := String(r["id"])
			if ids.has(rid):
				dup += 1
			ids[rid] = true
	check.call("eight_cats", ATTRS.CATS.size() == 8 and total_rows == 66)
	check.call("cat_names", str(cat_names) == str(["生存", "战斗", "射击", "近战", "采集", "机动", "隐蔽", "环境"]))
	check.call("ids_unique", dup == 0)
	# 2) 数值与 3D 实际机制常量一致（on:true 的项）
	player.model.equip_weapon("machete")
	var ok_base := absf(player.get_attr("hp_max") - Player3D.MAX_HP) < 0.001 \
		and absf(player.get_attr("move_speed") - Player3D.WALK_SPEED) < 0.001 \
		and absf(player.get_attr("sprint_speed") - Player3D.RUN_SPEED / Player3D.WALK_SPEED) < 0.01 \
		and absf(player.get_attr("reach_max") - 1.70) < 0.001 \
		and absf(player.get_attr("arc_deg") - 120.0) < 1.0 \
		and absf(player.get_attr("recover") - Player3D.ATTACK_RECOVER) < 0.001 \
		and absf(player.get_attr("detect_dist") - Player3D.CROUCH_SENSE_MUL) < 0.001 \
		and absf(player.get_attr("rare_drop") - ResourceNode3D.RARE_CHANCE * 100.0) < 0.01
	check.call("base_values_match_3d", ok_base)
	# 3) 文本型属性：近战/远程伤害文案非空且跟武器走（切撬棍后 reach_max 跟着变 1.76）
	var t1: String = player.attr_text("melee_atk")
	var t2: String = player.attr_text("ranged_atk")
	check.call("text_attrs", t1.find("柴刀") >= 0 and t1.find("撬棍") >= 0 and t2.find("步枪") >= 0 and t2.find("猎枪") >= 0)
	player.model.equip_weapon("crowbar")
	check.call("reach_follows_weapon", absf(player.get_attr("reach_max") - 1.76) < 0.001)
	player.model.equip_weapon("machete")
	# 4) 词条加成钩子：attr_flat / attr_pct 按 (base+flat)*(1+pct) 生效
	player.attr_flat["hp_max"] = 20.0
	player.attr_pct["hp_max"] = 0.10
	check.call("flat_pct_formula", absf(player.get_attr("hp_max") - 132.0) < 0.001)
	player.attr_flat.erase("hp_max")
	player.attr_pct.erase("hp_max")
	# 5) 未启用项面板显示「—」，启用项显示数值
	var rows_combat: Array = ATTRS.rows_of(1)
	var r_atk: Dictionary = rows_combat[0]
	var r_crit: Dictionary = rows_combat[2]
	check.call("off_rows_dash", String(ATTRS.value_text(player, r_atk)) != "—" and String(ATTRS.value_text(player, r_crit)) == "—")
	# 6) 面板开关与 HUD 触控：主界面已去掉「属性」圆钮（v0.83.2），改为开背包点右下「属性」开面板 → 切到「采集」大类 → 翻页 → 点关闭
	if hud.bag_open:
		hud.close_bag()
	hud.open_bag()
	hud._touch_down(81, hud._bag_attr_rect().get_center())
	hud._touch_up(81)
	var opened: bool = hud.attr_open and not hud.bag_open and not hud.has_method("_attr_btn_c")
	var cat_rect: Rect2 = hud._attr_cat_rect(4)
	hud._touch_down(82, cat_rect.get_center())
	hud._touch_up(82)
	var cat4: bool = hud.attr_cat == 4
	var pc4: int = ATTRS.page_count(4)
	var paged := false
	if pc4 > 1:
		hud._touch_down(83, hud._attr_pager_rect(1).get_center())
		hud._touch_up(83)
		paged = hud.attr_page == 1
	else:
		paged = true
	check.call("hud_open_attr", opened and hud.attr_open)
	check.call("hud_cat_switch", cat4 and hud.attr_page == 0 or paged)
	check.call("hud_pager", paged)
	hud._touch_down(84, hud._attr_close_rect().get_center())
	hud._touch_up(84)
	check.call("hud_close_attr", not hud.attr_open)
	# 7) 面板打开时锁角色操作；打开背包会自动关属性面板
	hud.open_attr()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var locked: bool = player.ui_menu_open
	hud.open_bag()
	check.call("menu_lock_and_bag_closes_attr", locked and not hud.attr_open and hud.bag_open)
	hud.close_bag()
	print("ATTR_RESULT pass=%d fail=%d rows=%d items=%s" % [int(cnts["pass"]), int(cnts["fail"]), total_rows, ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


# —————————————————— v0.76 人物属性面板 俯视角 HUD 演示（--attrdemo，约 9s） ——————————————————
func _setup_attrdemo() -> void:
	player.demo_control = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(0.0, 0.0, 0.15)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.close_bag()
		hud.attr_open = false
		hud.attr_cat = 0
		hud.attr_page = 0
		hud.show_toast("v0.76 人物属性：从 2D 版搬来的 8 大类属性总表（点右下「属性」开启）")
	for r in get_tree().get_nodes_in_group("resources"):
		if is_instance_valid(r) and (r as Node3D).global_position.distance_to(Vector3(0.0, 0.0, 0.0)) < 12.0:
			r.queue_free()
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	_cam_pos = player.global_position + CAM_OFFSET
	_at_t = 0.0
	_at_step = 0
	_at_done = false


func _run_attrdemo(delta: float) -> void:
	_at_t += delta
	match _at_step:
		0:
			if _at_t >= 0.9:
				_at_step = 1
				_at_t = 0.0
				_ud_tap(hud._bag_c(), 400)
				_ud_tap(hud._bag_attr_rect().get_center(), 401)
				hud.show_toast("① 主界面已去掉「属性」圆钮 → 打开背包点右下「属性」进人物属性总表：8 大类")
		1:
			if _at_t >= 1.7:
				_at_step = 2
				_at_t = 0.0
				_ud_tap(hud._attr_cat_rect(0).get_center(), 402)
		2:
			if _at_t >= 1.7:
				_at_step = 3
				_at_t = 0.0
				_ud_tap(hud._attr_cat_rect(1).get_center(), 403)
				hud.show_toast("② 战斗：近战 / 远程攻击随当前武器与枪械；暴击、格挡、闪避等 3D 未启用项灰「—」")
		3:
			if _at_t >= 1.9:
				_at_step = 4
				_at_t = 0.0
				_ud_tap(hud._attr_cat_rect(5).get_center(), 404)
				hud.show_toast("③ 机动：移动速度 3.4 m/s、冲刺 ×1.71（跑步 5.8 m/s）")
		4:
			if _at_t >= 1.7:
				_at_step = 5
				_at_t = 0.0
				_ud_tap(hud._attr_cat_rect(6).get_center(), 405)
				hud.show_toast("④ 隐蔽：蹲伏被丧尸察觉 ×0.60（CROUCH_SENSE_MUL）")
		5:
			if _at_t >= 1.7:
				_at_step = 6
				_at_t = 0.0
				_ud_tap(hud._attr_cat_rect(1).get_center(), 406)
		6:
			if _at_t >= 0.9:
				_at_step = 7
				_at_t = 0.0
				_ud_tap(hud._attr_close_rect().get_center(), 407)
				hud.show_toast("v0.76 人物属性：玩家侧 attr_flat / attr_pct 词条钩子已就位（装备 / 食物后续填）")
		7:
			if _at_t >= 1.5 and not _at_done:
				_at_done = true
				print("ATTR_DEMO_RESULT open=%s cat=%d closed=%s hp=%d move=%.2f" % [str(hud.attr_open), hud.attr_cat, str(not hud.attr_open), int(player.get_attr("hp_max")), player.get_attr("move_speed")])


# —————————————————— v0.77 装备格子（8 槽）俯视角 HUD 演示（--equipdemo，约 7.6s） ——————————————————
func _setup_equipdemo() -> void:
	player.demo_control = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(0.0, 0.0, 3.0)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.hp = player.MAX_HP
	player.hp_changed.emit(player.hp, player.MAX_HP)
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	player.gear_on = {"vest": "", "shorts": ""}
	player.gear_owned = {"hemp_shorts": false, "hemp_vest": false}
	player.model.set_gear("vest", "")
	player.model.set_gear("shorts", "")
	player.wep_slots = ["machete", "rifle"]
	player.wep_slot = 0
	player.inv["cloth"] = 10
	player.inv_changed.emit(player.inv)
	for r in get_tree().get_nodes_in_group("resources"):
		if is_instance_valid(r) and (r as Node3D).global_position.distance_to(Vector3(0.0, 0.0, 3.0)) < 14.0:
			r.queue_free()
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.close_bag()
		hud.attr_open = false
		hud.show_toast("v0.77 装备格子：从 2D 版人物装备栏搬来的 8 个槽位")
	_cam_pos = player.global_position + CAM_OFFSET
	_eq_t = 0.0
	_eq_step = 0
	_eq_done = false


func _run_equipdemo(delta: float) -> void:
	_eq_t += delta
	match _eq_step:
		0:
			if _eq_t >= 0.8:
				_eq_step = 1
				_eq_t = 0.0
				_ud_tap(hud._bag_c(), 501)
		1:
			if _eq_t >= 0.7:
				_eq_step = 2
				_eq_t = 0.0
				_ud_tap(hud._bag_tab_rect(0).get_center(), 502)
				hud.show_toast("① 背包右侧 = 实时人物 + 8 个装备槽：左列 头盔 / 护甲 / 鞋子 / 裤子，右列 主武器 / 副武器 / 背包 / 挂饰")
		2:
			if _eq_t >= 1.7:
				_eq_step = 3
				_eq_t = 0.0
				_ud_tap(hud._bag_gear_btn_rect(0).get_center(), 503)
				hud.show_toast("② 点「制作 布×3」→ 粗麻短裤进「裤子」槽并自动穿上（金框 = 已穿戴）")
		3:
			if _eq_t >= 1.4:
				_eq_step = 4
				_eq_t = 0.0
				_ud_tap(hud._bag_gear_btn_rect(1).get_center(), 504)
				hud.show_toast("③ 点「制作 布×4」→ 粗麻背心进「护甲」槽；主 / 副武器槽跟底部两格同步")
		4:
			if _eq_t >= 1.8:
				_eq_step = 5
				_eq_t = 0.0
				_ud_tap(hud._bag_close_rect().get_center(), 505)
				hud.show_toast("④ 关背包：粗麻背心 + 粗麻短裤穿好；头盔 / 鞋子 / 背包 / 挂饰槽已预留")
		5:
			if _eq_t >= 1.6 and not _eq_done:
				_eq_done = true
				var snap: Dictionary = player.equip_snapshot()
				print("EQUIP_DEMO_RESULT armor=%s pants=%s main=%s sub=%s others_empty=%s" % [String(snap["armor"]), String(snap["pants"]), String(snap["weapon_main"]), String(snap["weapon_sub"]), str(String(snap["helmet"]) == "" and String(snap["shoes"]) == "" and String(snap["bag"]) == "" and String(snap["accessory"]) == "")])


# —————————————————— v0.78 工作台制作系统（《明日之后》工作台口径，从 2D 版《废土孤影》station 搬来） ——————————————————
func _setup_stations() -> void:
	if not _stations.is_empty():
		return
	var spots := {
		"gear": Vector3(1.4, 0.0, -0.4),
		"ammo": Vector3(3.8, 0.0, -0.4),
		"medic": Vector3(6.2, 0.0, -0.4),
		"repair": Vector3(8.6, 0.0, -0.4),
	}
	for k in StationData.ORDER:
		var st: Node3D = StationScript.new()
		st.name = "Station_" + String(k)
		add_child(st)
		st.global_position = spots[k]
		st.setup(String(k), 0.0)
		_stations.append(st)
		_stations_by_kind[String(k)] = st
	if hud != null:
		hud.stations_ref = _stations_by_kind


func _update_stations(delta: float) -> void:
	if player == null or hud == null:
		return
	for st in _stations:
		if not is_instance_valid(st):
			continue
		_tick_station(st, delta)
		st.set_working(not st.queue.is_empty())
	var best = null
	var best_d := 2.9
	for st in _stations:
		if not is_instance_valid(st):
			continue
		var d: float = Vector2(player.global_position.x - st.global_position.x, player.global_position.z - st.global_position.z).length()
		if d < best_d:
			best_d = d
			best = st
	_near_station = best
	if best != null and not hud.bag_open and not hud.attr_open and not hud.build_open:
		hud.station_prompt = String(StationData.INFO[String(best.kind)]["prompt"])
		hud._near_station_kind = String(best.kind)
	else:
		hud.station_prompt = ""
		hud._near_station_kind = ""


func _tick_station(st, delta: float) -> void:
	var q: Array = st.queue
	if q.is_empty():
		return
	var rr: Array = StationData.recipes_of(String(st.kind))
	var guard := 0
	while not q.is_empty() and guard < 16:
		guard += 1
		var head: Dictionary = q[0]
		var idx: int = int(head.get("idx", -1))
		if idx < 0 or idx >= rr.size():
			q.pop_front()
			continue
		var rec: Dictionary = rr[idx]
		var total: float = maxf(float(head.get("total", 1.0)), 0.05)
		head["t"] = float(head.get("t", 0.0)) + delta
		delta = 0.0
		if float(head["t"]) < total:
			break
		head["t"] = float(head["t"]) - total
		head["d"] = int(head.get("d", 0)) + 1
		_station_deliver(st, rec)
		if int(head["d"]) >= int(head.get("k", 1)):
			q.pop_front()


func _station_deliver(st, rec: Dictionary) -> void:
	if player == null:
		return
	if st != null and st.has_method("flash_done"):
		st.flash_done()   # 制作完成：台子头顶冒出半透明的勾
	player.add_prof("craft", 12)   # v0.83.5 三维：工作台出货涨制作熟练度
	player.add_noise(float(Player3D.NOISE_GAIN["craft"]))   # v0.85 噪音：出货敲打 +2
	var txt := ""
	if String(rec.get("out_kind", "")) != "":
		var n: int = maxi(1, int(rec.get("n", 1)))
		player.add_item(String(rec["out_kind"]), n)
		txt = "%s ×%d" % [String(Player3D.ITEM_NAMES.get(String(rec["out_kind"]), String(rec["out_kind"]))), n]
	elif rec.get("ammo") is Dictionary and player.model != null:
		var am_n := 0
		for ak in rec["ammo"].keys():
			player.model.reserve_ammo[ak] = int(player.model.reserve_ammo.get(ak, 0)) + int(rec["ammo"][ak])
			am_n += int(rec["ammo"][ak])
		txt = "%s → 弹药 +%d" % [String(rec["title"]), am_n]
	elif String(rec.get("out_tool", "")) != "":
		var tk := String(rec["out_tool"])
		player.weapon_broken[tk] = false
		player.weapon_dur[tk] = player.weapon_max_dur(tk)
		player.stats_b["tools_crafted"] = int(player.stats_b.get("tools_crafted", 0)) + 1
		txt = "已做好「%s」（耐久满）" % String(rec["title"])
	elif bool(rec.get("repair_current", false)) and player.model != null:
		var ck: String = player.model.weapon_kind
		if player.weapon_max_dur(ck) > 0.0:
			player.weapon_broken[ck] = false
			player.weapon_dur[ck] = player.weapon_max_dur(ck)
		player.stats_b["repairs"] = int(player.stats_b.get("repairs", 0)) + 1
		txt = "「%s」耐久已修满" % String(rec["title"])
	elif bool(rec.get("repair_all", false)):
		for wk in player.weapon_dur.keys():
			if player.weapon_max_dur(String(wk)) > 0.0:
				player.weapon_broken[wk] = false
				player.weapon_dur[wk] = player.weapon_max_dur(String(wk))
		player.stats_b["repairs"] = int(player.stats_b.get("repairs", 0)) + 1
		txt = "全部近战耐久已修满"
	if player.is_inside_tree():
		player.crafted.emit("station")
	if txt != "":
		_play_surv_sfx("craft_done", -6.0)
		if hud != null:
			hud.show_toast("工作台出货：" + txt)
			if hud.station_open:
				hud.station_note("做好了：" + txt, true)
		FX3D.spawn_number(self, player.global_position + Vector3(0.0, 2.25, 0.0), txt, Color(0.52, 0.96, 0.62), hud.font, 44)


func _station_note(text: String, ok: bool = true) -> void:
	if hud != null:
		hud.station_note(text, ok)
		if not hud.station_open:
			hud.show_toast(text)


func _station_craft(kind: String, idx: int, want_k: int) -> void:
	var st = _stations_by_kind.get(kind, null)
	if st == null or player == null:
		return
	var rr: Array = StationData.recipes_of(kind)
	if idx < 0 or idx >= rr.size():
		return
	var rec: Dictionary = rr[idx]
	var title := String(rec["title"])
	if int(rec.get("req", 1)) > int(st.level):
		_station_note("%s 要升到 Lv.%d 才解锁" % [title, int(rec.get("req", 1))], false)
		return
	if st.queue.size() >= int(StationData.MAX_QUEUE):
		_station_note("队列满了（最多 %d 单），等前面的做完再来" % int(StationData.MAX_QUEUE), false)
		return
	if bool(rec.get("repair_current", false)):
		if player.model == null or player.weapon_max_dur(player.model.weapon_kind) <= 0.0:
			_station_note("先拿一把近战工具再来保养", false)
			return
	var cost: Dictionary = rec.get("cost", {})
	var aff := 99
	for ck in cost.keys():
		aff = mini(aff, int(player.inv.get(ck, 0)) / maxi(1, int(cost[ck])))
	if aff <= 0:
		_station_note("材料不够：%s" % StationData.cost_text(cost), false)
		return
	var k: int = clampi(want_k, 1, mini(aff, int(StationData.MAX_K)))
	for ck in cost.keys():
		player.add_item(String(ck), -int(cost[ck]) * k)
	var speed_mul: float = float(StationData.LV2_SPEED) if int(st.level) >= int(StationData.MAX_LEVEL) else 1.0
	var unit_t: float = maxf(float(rec.get("time", 1.0)) * speed_mul, 0.05)
	st.queue.append({"idx": idx, "k": k, "d": 0, "t": 0.0, "total": unit_t})
	_station_note("排上了：%s ×%d（第 %d 单，%.1fs/份）" % [title, k, st.queue.size(), unit_t], true)


func _station_cancel(kind: String, qi: int) -> void:
	var st = _stations_by_kind.get(kind, null)
	if st == null or player == null:
		return
	var q: Array = st.queue
	if qi < 0 or qi >= q.size():
		return
	var rr: Array = StationData.recipes_of(kind)
	var e: Dictionary = q[qi]
	var idx: int = int(e.get("idx", -1))
	if idx >= 0 and idx < rr.size():
		var cost: Dictionary = rr[idx].get("cost", {})
		var rem: int = maxi(0, int(e.get("k", 1)) - int(e.get("d", 0)))
		for ck in cost.keys():
			if rem > 0:
				player.add_item(String(ck), int(cost[ck]) * rem)
	q.remove_at(qi)
	_station_note("取消制作，退回剩余 %d 份的材料" % maxi(0, int(e.get("k", 1)) - int(e.get("d", 0))), true)


func _station_upgrade(kind: String) -> void:
	var st = _stations_by_kind.get(kind, null)
	if st == null or player == null:
		return
	if int(st.level) >= int(StationData.MAX_LEVEL):
		_station_note("已经是 Lv.%d 满级了" % int(StationData.MAX_LEVEL), false)
		return
	var cost: Dictionary = StationData.INFO[kind].get("up_cost", {})
	for ck in cost.keys():
		if int(player.inv.get(ck, 0)) < int(cost[ck]):
			_station_note("升级材料不够：需要 %s" % StationData.cost_text(cost), false)
			return
	for ck in cost.keys():
		player.add_item(String(ck), -int(cost[ck]))
	st.level = int(st.level) + 1
	_play_surv_sfx("craft_done", -4.0)
	_station_note("%s 升到 Lv.%d：解锁新配方，制作提速 25%%" % [String(StationData.INFO[kind]["name"]), int(st.level)], true)
	if hud != null:
		hud.show_toast("%s 升到 Lv.%d" % [String(StationData.INFO[kind]["name"]), int(st.level)])


# —————————————————— v0.79 工作台制作无头测试（--station，按类型分台 + 制作动画开关） ——————————————————
func _run_station_test() -> void:
	_setup_stations()
	for i in 8:
		await get_tree().physics_frame
	if hud == null or player == null or _stations.size() != 4:
		print("STATION_RESULT fail=1 items=no_setup")
		get_tree().quit(1)
		return
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	# 让队列手动推进：测试里直接 _tick_station 精确走时间
	player.global_position = Vector3(1.4, 0.0, 0.9)
	for st in _stations:
		st.queue.clear()
		st.level = 1
	player.inv["wood"] = 40
	player.inv["stone"] = 40
	player.inv["cloth"] = 30
	player.inv["parts"] = 40
	player.inv["bandage"] = 0
	player.inv_changed.emit(player.inv)
	var gear = _stations_by_kind["gear"]
	var ammo = _stations_by_kind["ammo"]
	var medic = _stations_by_kind["medic"]
	var repair = _stations_by_kind["repair"]
	# 1) 四台设施齐全 + 配方表 + 类型严格分离（每台只做自己那一类）
	check.call("stations_4", _stations_by_kind.has("gear") and _stations_by_kind.has("ammo") and _stations_by_kind.has("medic") and _stations_by_kind.has("repair"))
	check.call("recipes_counts", StationData.recipes_of("gear").size() == 6 and StationData.recipes_of("ammo").size() == 2 and StationData.recipes_of("medic").size() == 2 and StationData.recipes_of("repair").size() == 2)
	var split_ok := true
	for kk in StationData.ORDER:
		for rec in StationData.recipes_of(String(kk)):
			if StationData.recipe_class(rec) != String(kk):
				split_ok = false
	check.call("type_split", split_ok)
	check.call("no_weapon_in_non_gear", StationData.recipe_class(StationData.recipes_of("ammo")[0]) == "ammo" and StationData.recipe_class(StationData.recipes_of("medic")[0]) == "medic")
	# 2) Lv.1 锁着 req=2 的柴刀（装备台第 6 条）
	var parts0 := int(player.inv["parts"])
	_station_craft("gear", 5, 1)
	check.call("lv1_locked", gear.queue.is_empty() and int(player.inv["parts"]) == parts0 and gear.level == 1)
	# 3) 排单当场扣料 + 份数（医药台：绷带 布×2 ×3 份）
	player.inv["cloth"] = 10
	var cloth0 := int(player.inv["cloth"])
	_station_craft("medic", 0, 3)
	check.call("enqueue_deduct_k3", medic.queue.size() == 1 and int(medic.queue[0]["k"]) == 3 and int(player.inv["cloth"]) == cloth0 - 6 and absf(float(medic.queue[0]["total"]) - 1.0) < 0.001)
	# 4) 走时间：做完 1 份 → 出 1 卷；没到时间不提前出
	_tick_station(medic, 0.5)
	check.call("mid_no_output", int(player.inv["bandage"]) == 0 and int(medic.queue[0]["d"]) == 0)
	_tick_station(medic, 0.5)
	check.call("unit1_done", int(player.inv["bandage"]) == 1 and int(medic.queue[0]["d"]) == 1 and medic.queue.size() == 1)
	check.call("done_mark_on_deliver", medic._done_mark != null and medic._done_mark.visible and medic._done_t >= 0.0 and float(medic._done_mat.albedo_color.a) > 0.0)
	medic._process(2.1)
	check.call("done_mark_fade_out", not medic._done_mark.visible and medic._done_t < 0.0)
	_tick_station(medic, 2.0)
	check.call("order_done_k3", int(player.inv["bandage"]) == 3 and medic.queue.is_empty())
	# 5) 队列上限 6 单：第 7 单被拒（弹药台：粗制弹药箱 零件×3）
	for i in 6:
		_station_craft("ammo", 0, 1)
	var parts_try := int(player.inv["parts"])
	_station_craft("ammo", 1, 1)
	check.call("queue_max_6", ammo.queue.size() == 6 and int(player.inv["parts"]) == parts_try)
	# 6) 取消退料：退还未完成的份数
	ammo.queue.clear()
	player.inv["parts"] = 20
	_station_craft("ammo", 0, 2)
	_tick_station(ammo, 1.5)
	var parts_mid := int(player.inv["parts"])
	_station_cancel("ammo", 0)
	check.call("cancel_refund", int(player.inv["parts"]) == parts_mid + 3 and ammo.queue.is_empty())
	# 7) 升级 Lv.2：扣料 + 满级拒绝（装备台：零件6 + 木6）
	gear.level = 1
	var wood_b := int(player.inv["wood"])
	_station_upgrade("gear")
	check.call("upgrade_lv2", gear.level == 2 and int(player.inv["wood"]) == wood_b - 6 and int(player.inv["parts"]) == parts_mid + 3 - 6)
	_station_upgrade("gear")
	check.call("upgrade_capped", gear.level == 2)
	# 8) Lv.2 解锁柴刀 + 提速 25%
	_station_craft("gear", 5, 1)
	check.call("lv2_unlock_speed", gear.queue.size() == 1 and absf(float(gear.queue[0]["total"]) - 3.0 * 0.75) < 0.001)
	gear.queue.clear()
	# 9) 工具出货：石斧到账（耐久满、非损坏）
	player.weapon_dur["stone_axe"] = 1.0
	player.weapon_broken["stone_axe"] = true
	gear.level = 1
	_station_craft("gear", 0, 1)
	_tick_station(gear, 2.0)
	check.call("tool_deliver", absf(float(player.weapon_dur["stone_axe"]) - player.weapon_max_dur("stone_axe")) < 0.01 and not bool(player.weapon_broken.get("stone_axe", false)))
	# 10) 弹药出货进统一弹药池（弹药台：粗制弹药箱 → 弹药 +30，不分枪型）
	player.model.reserve_ammo["ammo"] = 0
	player.model.reserve_ammo.erase("rifle")
	_station_craft("ammo", 0, 1)
	_tick_station(ammo, 2.0)
	check.call("ammo_deliver", int(player.model.reserve_ammo.get("ammo", 0)) == 30 and player.model.reserve_ammo.get("shotgun", 0) == 0)
	# 10b) 弹药台 Lv.2 解锁精制弹药箱（req=2），Lv.1 时排不进去；任何枪都读同一个池
	player.inv["parts"] = 20
	player.inv["stone"] = 20
	_station_craft("ammo", 1, 1)
	var lv1_ammo_locked: bool = ammo.queue.is_empty()
	ammo.level = 2
	_station_craft("ammo", 1, 1)
	_tick_station(ammo, 3.0)
	check.call("ammo_lv2_unlock", lv1_ammo_locked and int(player.model.reserve_ammo.get("ammo", 0)) == 90 and player.model.get_reserve_ammo("shotgun") == 90 and player.model.get_reserve_ammo("uzi") == 90)
	# 11) 保养当前近战（修理台）
	player.inv["parts"] = 20
	player.model.equip_weapon("machete")
	player.weapon_dur["machete"] = 12.0
	player.weapon_broken["machete"] = false
	_station_craft("repair", 0, 1)
	_tick_station(repair, 2.0)
	check.call("repair_current", absf(float(player.weapon_dur["machete"]) - player.weapon_max_dur("machete")) < 0.01)
	# 12) Lv.2 大修全部近战 + 医药台 Lv.2 精制绷带 ×2
	player.inv["stone"] = 20
	player.inv["cloth"] = 10
	player.inv["parts"] = 20
	repair.level = 2
	player.weapon_dur["crowbar"] = 5.0
	player.weapon_dur["shovel"] = 3.0
	player.weapon_broken["shovel"] = true
	_station_craft("repair", 1, 1)
	_tick_station(repair, 3.0)
	medic.level = 2
	var band0 := int(player.inv["bandage"])
	_station_craft("medic", 1, 1)
	_tick_station(medic, 3.0)
	check.call("repair_all", absf(float(player.weapon_dur["crowbar"]) - player.weapon_max_dur("crowbar")) < 0.01 and absf(float(player.weapon_dur["shovel"]) - player.weapon_max_dur("shovel")) < 0.01 and not bool(player.weapon_broken.get("shovel", false)))
	check.call("medic_lv2_bandage2", int(player.inv["bandage"]) == band0 + 2)
	# 13) 制作中动画开关：排单 → working=true / 队列空 → working=false；动画节点真实转动
	gear.level = 1
	gear.queue.clear()
	_ud_tick_work(0.016)
	check.call("idle_not_working", not gear.working and not ammo.working)
	_station_craft("gear", 0, 1)
	_update_stations(0.016)
	var h_rot0: float = (gear._anim["hammer"] as Node3D).rotation.x
	gear._process(0.12)
	var h_rot1: float = (gear._anim["hammer"] as Node3D).rotation.x
	_station_craft("ammo", 0, 1)
	_update_stations(0.016)
	var l_rot0: float = (ammo._anim["lever"] as Node3D).rotation.x
	ammo._process(0.3)
	var l_rot1: float = (ammo._anim["lever"] as Node3D).rotation.x
	check.call("working_flag_and_anim", gear.working and ammo.working and absf(h_rot1 - h_rot0) > 0.02 and absf(l_rot1 - l_rot0) > 0.02 and gear._sparks != null and gear._sparks.emitting and ammo._sparks == null)
	gear.queue.clear()
	ammo.queue.clear()
	_update_stations(0.016)
	check.call("working_off_when_queue_empty", not gear.working and not ammo.working and not gear._sparks.emitting)
	# 14) HUD：靠近提示 + 圆钮点开面板 + 点配方行 / 步进 / 制作按钮走 st_craft / 升级
	player.global_position = Vector3(1.4, 0.0, 0.9)
	gear.queue.clear()
	_update_stations(0.016)
	await get_tree().physics_frame
	check.call("hud_near_prompt", hud.station_prompt == "装备台" and _near_station == gear)
	var hit_btn: bool = hud._touch_down(-9, hud._station_btn_c())
	check.call("hud_open_by_btn", hit_btn and hud.station_open and hud.station_kind == "gear")
	hud._touch_down(90, hud._st_row_rect(1).get_center())
	hud._touch_up(90)
	check.call("hud_select_row", hud.station_sel == 1)
	player.inv["wood"] = 20
	player.inv["stone"] = 20
	player.inv["parts"] = 20
	hud._touch_down(91, hud._st_plus_rect().get_center())
	hud._touch_up(91)
	hud._touch_down(92, hud._st_plus_rect().get_center())
	hud._touch_up(92)
	var qty_ok: bool = hud.station_qty == 3
	hud._touch_down(93, hud._st_craft_rect().get_center())
	hud._touch_up(93)
	check.call("hud_qty_craft", qty_ok and gear.queue.size() == 1 and int(gear.queue[0]["k"]) == 3)
	gear.queue.clear()
	hud._touch_down(94, hud._st_up_rect().get_center())
	hud._touch_up(94)
	check.call("hud_click_upgrade", hud.station_open and gear.level == 2)
	hud._touch_down(95, hud._st_close_rect().get_center())
	hud._touch_up(95)
	check.call("hud_close", not hud.station_open)
	# 15) 面板打开时锁角色操作
	hud.open_station("medic")
	await get_tree().physics_frame
	await get_tree().physics_frame
	_update_survival(0.016)
	check.call("menu_lock", player.ui_menu_open)
	hud.close_station()
	print("STATION_RESULT pass=%d fail=%d items=%s" % [int(cnts["pass"]), int(cnts["fail"]), ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


func _ud_tick_work(dt: float) -> void:
	for st in _stations:
		if is_instance_valid(st):
			st.set_working(not st.queue.is_empty())
			st._process(dt)


# —————————————————— v0.79 工作台制作 俯视角 HUD 演示（--stationdemo，约 17.5s） ——————————————————
func _setup_stationdemo() -> void:
	player.demo_control = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(1.4, 0.0, 1.9)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.hp = player.MAX_HP
	player.hp_changed.emit(player.hp, player.MAX_HP)
	player.model.set_gun_aim(false)
	player.model.equip_weapon("machete")
	player.wep_slots = ["machete", "rifle"]
	player.wep_slot = 0
	player.inv["wood"] = 24
	player.inv["stone"] = 16
	player.inv["cloth"] = 12
	player.inv["parts"] = 30
	player.inv["bandage"] = 0
	player.inv_changed.emit(player.inv)
	player.weapon_dur["crowbar"] = 20.0
	player.weapon_broken["crowbar"] = false
	player.model.reserve_ammo["ammo"] = 0
	for r in get_tree().get_nodes_in_group("resources"):
		if is_instance_valid(r) and (r as Node3D).global_position.distance_to(Vector3(4.0, 0.0, 0.0)) < 16.0:
			r.queue_free()
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z):
			z.queue_free()
	_setup_stations()
	for k in _stations_by_kind.keys():
		var st = _stations_by_kind[k]
		st.queue.clear()
		st.level = 1
		st.set_working(false)
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.close_bag()
		hud.attr_open = false
		hud.station_open = false
		hud.station_prompt = ""
		hud.show_toast("v0.79 工作台按类型分台：装备台(武器·工具) / 弹药台 / 医药台 / 修理台，制作时台上有动作")
	_cam_pos = player.global_position + CAM_OFFSET
	_stn_t = 0.0
	_stn_step = 0
	_stn_done = false


func _run_stationdemo(delta: float) -> void:
	_stn_t += delta
	var gear = _stations_by_kind.get("gear", null)
	var ammo = _stations_by_kind.get("ammo", null)
	var medic = _stations_by_kind.get("medic", null)
	match _stn_step:
		0:
			if _stn_t >= 0.9:
				_stn_step = 1
				_stn_t = 0.0
				_ud_tap(hud._station_btn_c(), 601)
				hud.show_toast("① 装备制作台只做武器·工具（石斧/石镐/撬棍/工兵铲/火把，Lv.2 柴刀）——不再混造弹药绷带")
		1:
			if _stn_t >= 1.7:
				_stn_step = 2
				_stn_t = 0.0
				_ud_tap(hud._st_row_rect(2).get_center(), 602)
				hud.show_toast("② 选「撬棍」→ 右侧材料（有/需）+ 份数 −/＋ + 制作")
		2:
			if _stn_t >= 0.9:
				_stn_step = 3
				_stn_t = 0.0
				_ud_tap(hud._st_plus_rect().get_center(), 603)
				_ud_tap(hud._st_plus_rect().get_center(), 604)
				hud.show_toast("③ 定 3 份 → 点「制 作」排单：当场扣料，队头按份走时间")
		3:
			if _stn_t >= 0.8:
				_stn_step = 4
				_stn_t = 0.0
				_ud_tap(hud._st_craft_rect().get_center(), 605)
				hud.show_toast("④ 已排进制作队列（2.2s/份 × 3 份）：关面板走人，装备台上的铁锤会自己一锤一锤敲")
		4:
			if _stn_t >= 1.5:
				_stn_step = 5
				_stn_t = 0.0
				_ud_tap(hud._st_close_rect().get_center(), 606)
		5:
			if _stn_t >= 0.45:
				_stn_step = 6
				_stn_t = 0.0
				player.global_position = Vector3(4.8, 0.0, 1.8)
				player.velocity = Vector3.ZERO
				player.reset_motion()
				player.facing = Vector3(-0.55, 0.0, -1.0).normalized()
		6:
			if _stn_t >= 0.9:
				_stn_step = 7
				_stn_t = 0.0
				_ud_tap(hud._station_btn_c(), 607)
				hud.show_toast("⑤ 弹药工作台只做弹药箱（粗制弹药箱→弹药 ×30，Lv.2 精制弹药箱→弹药 ×60）——弹药不分枪型，所有枪共用，压杆跟着制作上下压")
		7:
			if _stn_t >= 1.4:
				_stn_step = 8
				_stn_t = 0.0
				_ud_tap(hud._st_row_rect(0).get_center(), 608)
				_ud_tap(hud._st_craft_rect().get_center(), 609)
				hud.show_toast("⑥ 排一单「粗制弹药箱」（弹药 +30）：各台队列各自独立走")
		8:
			if _stn_t >= 1.2:
				_stn_step = 9
				_stn_t = 0.0
				_ud_tap(hud._st_close_rect().get_center(), 610)
		9:
			if _stn_t >= 0.4:
				_stn_step = 10
				_stn_t = 0.0
				player.global_position = Vector3(7.2, 0.0, 1.8)
				player.velocity = Vector3.ZERO
				player.reset_motion()
				player.facing = Vector3(-0.55, 0.0, -1.0).normalized()
		10:
			if _stn_t >= 0.9:
				_stn_step = 11
				_stn_t = 0.0
				_ud_tap(hud._station_btn_c(), 611)
				hud.show_toast("⑦ 医药台只做绷带（Lv.2 精制绷带 ×2）——制作时绷带卷在滚、搅拌棒在搅药水")
		11:
			if _stn_t >= 1.3:
				_stn_step = 12
				_stn_t = 0.0
				_ud_tap(hud._st_row_rect(1).get_center(), 612)
				hud.show_toast("⑧ Lv.1 时「精制绷带」显示 Lv.2 解锁；点右上「升级 Lv.2」（布8 木4）→ 解锁并提速 25%")
		12:
			if _stn_t >= 1.0:
				_stn_step = 13
				_stn_t = 0.0
				_ud_tap(hud._st_up_rect().get_center(), 613)
		13:
			if _stn_t >= 0.9:
				_stn_step = 14
				_stn_t = 0.0
				_ud_tap(hud._st_craft_rect().get_center(), 614)
				hud.show_toast("⑨ 升级后再点「制 作」：精制绷带 ×2 排进医药台队列")
		14:
			if _stn_t >= 0.5:
				_stn_step = 15
				_stn_t = 0.0
				_ud_tap(hud._st_close_rect().get_center(), 615)
				hud.show_toast("v0.80 弹药统一：弹药台只做弹药箱（粗制/精制），出通用弹药所有枪共用 · 做完头顶冒 ✓")
		15:
			if _stn_t >= 2.8 and not _stn_done:
				_stn_done = true
				print("STATION_DEMO_RESULT gear_lv=%d medic_lv=%d gear_q=%d ammo_q=%d medic_q=%d crowbar_dur=%.0f bandage=%d ammo=%d wood=%d cloth=%d parts=%d" % [int(gear.level), int(medic.level), gear.queue.size(), ammo.queue.size(), medic.queue.size(), float(player.weapon_dur.get("crowbar", 0.0)), int(player.inv.get("bandage", 0)), int(player.model.reserve_ammo.get("ammo", 0)), int(player.inv.get("wood", 0)), int(player.inv.get("cloth", 0)), int(player.inv.get("parts", 0))])

# —————————————————— v0.81 多楼层家园建造（楼板/楼梯/半身墙/矮墙 + 逐层承重墙等级门槛）：无头测试（--floor） ——————————————————

func _run_floor_test() -> void:
	for i in 4:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	var bs: Node = build_sys
	var BP = BuildPieceScript
	bs.demo_control_build = true
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	_bd_clear_area(Vector3(13.0, 0.0, 15.0), 30.0)
	await get_tree().physics_frame
	player.global_position = Vector3(15.0, 0.0, 20.0)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	await get_tree().physics_frame
	await get_tree().physics_frame

	player.add_item("wood", 600 - int(player.inv.get("wood", 0)))
	player.add_item("stone", 400 - int(player.inv.get("stone", 0)))
	player.add_item("parts", 100 - int(player.inv.get("parts", 0)))
	player.add_item("cloth", 40 - int(player.inv.get("cloth", 0)))
	bs.open_build()
	await get_tree().physics_frame
	(check as Callable).call("unlock_default", int(bs.unlocked_floors) == 2)

	# 1) 1F 四面木墙（格 (6,7) 中心 13,15）
	var wpts := [Vector3(13, 0, 14), Vector3(13, 0, 16), Vector3(12, 0, 15), Vector3(14, 0, 15)]
	var w_ok := true
	for pt in wpts:
		if not bs.do_build("wall", pt):
			w_ok = false
	(check as Callable).call("walls_1f_4", w_ok and bs.pieces.has("e:h:6,7") and bs.pieces.has("e:h:6,8") and bs.pieces.has("e:v:6,7") and bs.pieces.has("e:v:7,7"))
	var w1: Node = bs.pieces.get("e:h:6,7", null)
	(check as Callable).call("wall_layer_1f", w1 != null and w1._body != null and w1._body.collision_layer == 1 and int(w1.level) == 0)

	# 2) 没楼梯走不上去 → 不能盖 2F 楼板
	(check as Callable).call("slab2_needs_stair", (not bs.do_build("slab", Vector3(13, 0, 15))) and not bs.pieces.has("b:6,7@1"))

	# 3) 楼梯（朝西：edge_dir=3 → yaw 270°，低端在东 x=15.95，高端在西 x=14.05 接 2F 楼板）
	bs.edge_dir = 3
	(check as Callable).call("stair_built", bs.do_build("stair", Vector3(15, 0, 15)) and bs.pieces.has("t:7,7") and int(bs.pieces["t:7,7"].level) == 0)

	# 4) 2F 楼板正下方要有一面承重墙托着：没墙的格 (8,7) 被拒
	(check as Callable).call("slab2_needs_wall", (not bs.do_build("slab", Vector3(17, 0, 15))) and not bs.pieces.has("b:8,7"))
	(check as Callable).call("slab2_ok", bs.do_build("slab", Vector3(13, 0, 15)) and bs.pieces.has("b:6,7@1") and absf(bs.pieces["b:6,7@1"].global_position.y - 2.4) < 0.01 and int(bs.pieces["b:6,7@1"].level) == 1)

	# 5) 支撑高度：1F 地面 / 楼板 / 楼梯斜坡
	(check as Callable).call("surface_ground", absf(bs.surface_height(Vector3(13, 0, 15), 0.0)) < 0.01)
	(check as Callable).call("surface_under_slab", absf(bs.surface_height(Vector3(13, 0, 15), 0.0)) < 0.01)
	(check as Callable).call("surface_slab", absf(bs.surface_height(Vector3(13, 2.4, 15), 2.4) - 2.4) < 0.01)
	(check as Callable).call("surface_stair_mid", absf(bs.surface_height(Vector3(15, 1.2, 15), 1.2) - 1.2) < 0.08)
	(check as Callable).call("surface_stair_low", bs.surface_height(Vector3(15.95, 0.0, 15), 0.0) < 0.25 and bs.surface_height(Vector3(14.05, 2.4, 15), 2.4) > 2.2)

	# 6) 实际走楼梯：从东侧 x=16.6 往西走 → 高度连续升到 2.4，踩上 2F 楼板
	player.global_position = Vector3(16.6, 0.0, 15.0)
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	player.demo_move = Vector3(-1.0, 0.0, 0.0)
	var mid_y := -1.0
	for i in 70:
		await get_tree().physics_frame
		if i == 24:
			mid_y = player.global_position.y
	player.demo_move = Vector3.ZERO
	await get_tree().physics_frame
	var on_slab: bool = absf(player.global_position.y - 2.4) < 0.12 and player.global_position.x < 14.0 and player.global_position.x > 12.3
	(check as Callable).call("climb_continuous", mid_y > 0.15 and mid_y < 2.2)
	(check as Callable).call("walk_on_slab", on_slab)
	(check as Callable).call("player_level_2f", int(bs.player_level()) == 1)
	# 1F 时看不到 2F 构件（防俯视遮挡）；上到 2F 才显示（上面已自动切到 view_level=1）
	(check as Callable).call("view_2f_visible", bs.pieces["b:6,7@1"].visible == true and bs.pieces["b:6,7@1"].visible == (int(bs.view_level) >= 1))

	# 7) 未解锁层：默认只解锁 2 层 → 3F 楼板被拒
	(check as Callable).call("unlock_3f_blocked", (not bs.do_build("slab", Vector3(13, 0, 15))) and not bs.pieces.has("b:6,7@2") and int(bs.unlocked_floors) == 2)
	bs.set_unlocked_floors(5)
	await get_tree().physics_frame
	(check as Callable).call("unlock_set_5", int(bs.unlocked_floors) == 5)

	# 8) 3F：先要有 2F→3F 楼梯（放在 2 层） + 2F 四面墙
	(check as Callable).call("stair_2f_built", bs.edge_dir == 3 and bs.do_build("stair", Vector3(15, 0, 15)) and bs.pieces.has("t:7,7@1"))
	bs.edge_dir = 0
	var w2_ok := true
	for pt in wpts:
		if not bs.do_build("wall", pt):
			w2_ok = false
	(check as Callable).call("walls_2f_4", w2_ok and bs.pieces.has("e:h:6,7@1") and bs.pieces.has("e:v:7,7@1"))
	var w2: Node = bs.pieces.get("e:h:6,7@1", null)
	(check as Callable).call("wall_layer_2f", w2 != null and w2._body != null and w2._body.collision_layer == 2)
	# 全是木墙（Lv1）→ 3F 被拒，原因点名石墙
	var pv3: Dictionary = bs.resolve_preview(Vector3(13, 0, 15))
	var slab_old: String = bs.cur_piece
	bs.cur_piece = "slab"
	pv3 = bs.resolve_preview(Vector3(13, 0, 15))
	bs.cur_piece = slab_old
	(check as Callable).call("f3_needs_stone", (not bool(pv3["ok"])) and String(pv3["reason"]).contains("石墙") and (not bs.do_build("slab", Vector3(13, 0, 15))))

	# 9) 只把 1F 墙升到石墙仍不够（下面两层都要）→ 2F 也全升石墙 → 3F 通过
	var up_ok := true
	for k in ["e:h:6,7", "e:h:6,8", "e:v:6,7", "e:v:7,7"]:
		var p1: Node = bs.pieces.get(k, null)
		if p1 == null or not bs.do_upgrade(p1):
			up_ok = false
	(check as Callable).call("f3_after_1f_stone_still_blocked", up_ok and (not bs.do_build("slab", Vector3(13, 0, 15))))
	for k in ["e:h:6,7@1", "e:h:6,8@1", "e:v:6,7@1", "e:v:7,7@1"]:
		var p2: Node = bs.pieces.get(k, null)
		if p2 == null or not bs.do_upgrade(p2):
			up_ok = false
	(check as Callable).call("f3_ok_after_stone", up_ok and bs.do_build("slab", Vector3(13, 0, 15)) and bs.pieces.has("b:6,7@2") and absf(bs.pieces["b:6,7@2"].global_position.y - 4.8) < 0.01)

	# 10) 上到 3F 试盖 4F：下面要全铁墙（三级）→ 被拒
	player.global_position = Vector3(13.0, 4.8, 15.0)
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	(check as Callable).call("player_level_3f", int(bs.player_level()) == 2 and absf(player.global_position.y - 4.8) < 0.12)
	bs.cur_piece = "slab"
	var pv4: Dictionary = bs.resolve_preview(Vector3(13, 0, 15))
	bs.cur_piece = slab_old
	(check as Callable).call("f4_needs_iron_or_stair", (not bool(pv4["ok"])) and (not bs.do_build("slab", Vector3(13, 0, 15))))

	# 11) 补齐：3F→4F 楼梯 + 3F 四面墙（木，升到铁）+ 1F/2F 全升铁 → 4F 通过
	check.call("stair_3f_built", bs.do_build("stair", Vector3(15, 0, 15)) and bs.pieces.has("t:7,7@2"))
	bs.edge_dir = 0
	var w3_ok := true
	for pt in wpts:
		if not bs.do_build("wall", pt):
			w3_ok = false
	# 2F 墙升到铁（此时 1F=石、3F=木）→ 仍被拒
	var up4_ok := true
	for k in ["e:h:6,7@1", "e:h:6,8@1", "e:v:6,7@1", "e:v:7,7@1"]:
		var p3: Node = bs.pieces.get(k, null)
		if p3 == null or not bs.do_upgrade(p3):
			up4_ok = false
	(check as Callable).call("f4_still_blocked_2f_wood", w3_ok and up4_ok and (not bs.do_build("slab", Vector3(13, 0, 15))))
	# 1F 石→铁；3F 木→石→铁
	for k in ["e:h:6,7", "e:h:6,8", "e:v:6,7", "e:v:7,7"]:
		var p4: Node = bs.pieces.get(k, null)
		if p4 == null or not bs.do_upgrade(p4):
			up4_ok = false
	for k in ["e:h:6,7@2", "e:h:6,8@2", "e:v:6,7@2", "e:v:7,7@2"]:
		var p5: Node = bs.pieces.get(k, null)
		if p5 == null:
			up4_ok = false
		else:
			if not bs.do_upgrade(p5):
				up4_ok = false
			if not bs.do_upgrade(p5):
				up4_ok = false
	(check as Callable).call("f4_ok_after_iron", up4_ok and bs.do_build("slab", Vector3(13, 0, 15)) and bs.pieces.has("b:6,7@3") and absf(bs.pieces["b:6,7@3"].global_position.y - 7.2) < 0.01)

	# 12) 5F：软上限 5 层；升到 4F 后再盖 5F 需要 4F 也有承重墙 + 楼梯 → 被拒
	player.global_position = Vector3(13.0, 7.2, 15.0)
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	(check as Callable).call("player_level_4f", int(bs.player_level()) == 3 and absf(player.global_position.y - 7.2) < 0.12)
	(check as Callable).call("f5_blocked_no_4f_walls", (not bs.do_build("slab", Vector3(13, 0, 15))) and not bs.pieces.has("b:6,7@4"))
	bs.set_unlocked_floors(9)
	(check as Callable).call("unlock_clamped_5", int(bs.unlocked_floors) == 5)

	# 13) 半身墙 / 矮墙：高度、碰撞层、升阶链（木→石→铁）
	player.global_position = Vector3(17.0, 0.0, 15.6)
	player.velocity = Vector3.ZERO
	player.demo_move = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	bs.edge_dir = 0
	var hw_ok: bool = bs.do_build("halfwall", Vector3(17, 0, 12))
	var lw_ok: bool = bs.do_build("lowwall", Vector3(17, 0, 14))
	var hw: Node = bs.pieces.get("e:h:8,6", null)
	var lw: Node = bs.pieces.get("e:h:8,7", null)
	(check as Callable).call("halfwall_lowwall_built", hw_ok and lw_ok and hw != null and lw != null and absf(BP.height_of("halfwall") - 1.1) < 0.001 and absf(BP.height_of("lowwall") - 0.55) < 0.001 and hw._body != null and hw._body.collision_layer == 1)
	var hw_up: bool = hw != null and bs.do_upgrade(hw) and hw.tier == 2 and absf(hw.max_hp - 420.0) < 0.1
	hw_up = hw_up and hw != null and bs.do_upgrade(hw) and hw.tier == 3 and absf(hw.max_hp - 900.0) < 0.1
	var hw_max: bool = hw != null and bs.do_upgrade(hw) == false and hw.tier == 3
	var lw_up: bool = lw != null and bs.do_upgrade(lw) and lw.tier == 2 and absf(lw.max_hp - 230.0) < 0.1
	(check as Callable).call("halfwall_upgrade_chain", hw_up and hw_max)
	(check as Callable).call("lowwall_upgrade", lw_up)

	# 14) 回到 1F：2F 构件自动隐藏（防俯视遮挡），楼板/楼梯不可修理
	player.demo_move = Vector3.ZERO
	player.global_position = Vector3(17.0, 0.0, 15.6)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	var pb: Node = bs.pieces.get("b:6,7@1", null)
	var pw2: Node = bs.pieces.get("e:h:6,7@1", null)
	var pw1: Node = bs.pieces.get("e:h:6,7", null)
	(check as Callable).call("view_1f_hides_upper", int(bs.view_level) == 0 and pb != null and pb.visible == false and pw2 != null and pw2.visible == false and pw1 != null and pw1.visible == true)
	var pt1: Node = bs.pieces.get("t:7,7", null)
	(check as Callable).call("slab_stair_no_repair", pb != null and pt1 != null and bs.do_repair(pb) == false and bs.do_repair(pt1) == false)

	bs.close_build()
	print("FLOOR_RESULT pass=%d fail=%d pieces=%d %s" % [int(cnts["pass"]), int(cnts["fail"]), bs.pieces.size(), ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


# —————————————————— v0.81 多楼层家园建造：正式俯视角演示（--floordemo） ——————————————————

func _run_floordemo(delta: float) -> void:
	_fd_t += delta
	var t := _fd_t
	var bs: Node = build_sys
	# 2×2 四格屋：A(5,6) B(6,6) / C(5,7) D(6,7)，东侧 (7,7) 放楼梯
	var perim := [Vector3(11, 0, 12), Vector3(13, 0, 12), Vector3(14, 0, 13), Vector3(14, 0, 15), Vector3(13, 0, 16), Vector3(11, 0, 16), Vector3(10, 0, 15), Vector3(10, 0, 13)]
	var slabs := [Vector3(13, 0, 15), Vector3(13, 0, 13), Vector3(11, 0, 13), Vector3(11, 0, 15)]
	if _bd_once(0, t >= 0.02):
		_bd_clear_area(Vector3(12.0, 0.0, 14.0), 26.0)
		player.global_position = Vector3(17.4, 0.0, 15.0)
		player.velocity = Vector3.ZERO
		player.yaw = PI * 0.5
		player.rotation.y = PI * 0.5
		player.facing = Vector3(-1.0, 0.0, 0.0)
		player.demo_move = Vector3.ZERO
		player.add_item("wood", 600 - int(player.inv.get("wood", 0)))
		player.add_item("stone", 400 - int(player.inv.get("stone", 0)))
		player.add_item("parts", 80 - int(player.inv.get("parts", 0)))
		player.add_item("cloth", 20 - int(player.inv.get("cloth", 0)))
		player.model.equip_weapon("machete")
		hud.title_alpha = 0.0
	if _bd_once(1, t >= 0.7):
		_on_hud_action("toggle_build")
		hud.show_toast("v0.81 家园多楼层：层高 2.4m · 楼板 / 楼梯 / 半身墙 / 矮墙（明日之后口径）")
	# 1F 外围 8 面木墙（2×2 四格一间屋）
	for i in perim.size():
		if _bd_once(100 + i, t >= 1.2 + float(i) * 0.34):
			if i == 0:
				_on_hud_action("build_piece:wall")
				bs.set_preview_at(perim[0])
			else:
				_on_hud_action("build_confirm")
			if i + 1 < perim.size():
				bs.set_preview_at(perim[i + 1])
	# 木楼梯：旋转 3 次朝西（低端在东，往西走上 2F 进 D 格）
	if _bd_once(10, t >= 4.1):
		_on_hud_action("build_piece:stair")
		bs.set_preview_at(Vector3(15, 0, 15))
		hud.show_toast("② 木楼梯：占一格 2m×2m 斜上 2.4m，旋转键换 4 个朝向")
	for i in 3:
		if _bd_once(110 + i, t >= 4.6 + float(i) * 0.25):
			_on_hud_action("build_rotate")
	if _bd_once(11, t >= 5.4):
		_on_hud_action("build_confirm")
		player.model.equip_weapon("torch")
		hud.show_toast("楼梯朝西：点把火把照亮，从东侧低端走上去接 2 层楼板")
	# 2F 木楼板：铺在头顶 4 格（每格下面 1F 有承重墙托着）
	if _bd_once(12, t >= 5.95):
		_on_hud_action("build_piece:slab")
		bs.set_preview_at(slabs[0])
		hud.show_toast("③ 木楼板铺在头顶（2F 地面 2.4m）——站 1 层看不见，上楼才显示")
	for i in range(1, slabs.size()):
		if _bd_once(200 + i, t >= 6.55 + float(i - 1) * 0.45):
			_on_hud_action("build_confirm")
			bs.set_preview_at(slabs[i])
	if _bd_once(13, t >= 6.55 + float(slabs.size() - 1) * 0.45):
		_on_hud_action("build_confirm")
		hud.show_toast("4 格 2F 楼板铺好：每格正下方都要有一面承重墙（木墙就够）")
	# 走上楼梯到 2F 房间中央
	if _bd_once(14, t >= 8.35):
		_on_hud_action("build_piece:floor")
		bs.set_preview_at(Vector3(17, 0, 15))
		player.demo_move = Vector3(-1.0, 0.0, 0.0)
		hud.show_toast("④ 走上木楼梯：高度连续升到 2.4m，2 层构件自动显现（1 层墙不再挡你）")
	if _bd_once(15, t >= 8.35 and player.global_position.x <= 12.45 and player.global_position.y > 2.0):
		player.demo_move = Vector3.ZERO
		hud.show_toast("到 2 层了：脚下是木楼板，视野只显示到本层（俯视不挡）")
	# 2F 半身墙（北 2 面 + 西 2 面）
	var hw2 := [Vector3(11, 0, 12), Vector3(13, 0, 12), Vector3(10, 0, 13), Vector3(10, 0, 15)]
	if _bd_once(20, t >= 10.3):
		_on_hud_action("build_piece:halfwall")
		bs.set_preview_at(hw2[0])
	for i in range(1, hw2.size()):
		if _bd_once(300 + i, t >= 10.8 + float(i - 1) * 0.42):
			_on_hud_action("build_confirm")
			bs.set_preview_at(hw2[i])
	if _bd_once(21, t >= 10.8 + float(hw2.size() - 1) * 0.42):
		_on_hud_action("build_confirm")
		hud.show_toast("⑤ 半身墙（高 1.10m）：2 层护栏，能升石/铁，挡人不挡视线")
	# 2F 东侧矮墙（2 面）
	var lw2 := [Vector3(14, 0, 13), Vector3(14, 0, 15)]
	if _bd_once(22, t >= 12.75):
		_on_hud_action("build_piece:lowwall")
		bs.set_preview_at(lw2[0])
	if _bd_once(23, t >= 13.15):
		_on_hud_action("build_confirm")
		bs.set_preview_at(lw2[1])
	if _bd_once(24, t >= 13.55):
		_on_hud_action("build_confirm")
		hud.show_toast("⑥ 矮墙（高 0.55m）：比半身墙还矮一半，窗台 / 阳台边用")
	# 试盖 3 层：被石墙门槛拒绝（红色幽灵 + 原因）
	if _bd_once(25, t >= 14.3):
		_on_hud_action("build_piece:slab")
		bs.set_preview_at(Vector3(13, 0, 15))
		hud.show_toast("⑦ 直接盖 3 层被拒：3 层起下面两层承重墙必须全升到石墙（二级）")
	if _bd_once(26, t >= 16.6):
		hud.show_toast("v0.81 规则：2 层无门槛 · 3 层要两层石墙 · 4 层起下面全铁墙 · 每层要楼梯连通 · 营地等级解锁层数")


# ———————————————— v0.84 存档读档 + 死亡掉落回收 ——————————————————
func _resolve_save_path() -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--savefile="):
			return String(a).substr(11)
	return "user://zombie3d_save.json"


func _setup_save_load() -> void:
	if player != null and not player.died.is_connected(_on_player_died):
		player.died.connect(_on_player_died)
	if hud != null:
		hud.bags_ref = _death_bags
	if _normal_play and FileAccess.file_exists(_save_file):
		load_now(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _normal_play and player != null and not player.dead:
			save_now("", true)


func _setup_interactive() -> void:
	_setup_stations()
	_setup_survival()


func _collect_save() -> Dictionary:
	var crates_state: Array = []
	for cr in _crates:
		if cr != null and is_instance_valid(cr):
			crates_state.append({"looted": bool(cr.looted)})
		else:
			crates_state.append({"looted": false})
	var st_state := {}
	for k in _stations_by_kind.keys():
		var st = _stations_by_kind[k]
		if st != null and is_instance_valid(st):
			st_state[String(k)] = {"level": int(st.level), "queue": st.queue.duplicate(true)}
	var b_state: Array = []
	if build_sys != null:
		b_state = build_sys.get_save_data()
	var bags: Array = []
	for bg in _death_bags:
		if bg != null and is_instance_valid(bg) and not bool(bg.get("picked")):
			bags.append({
				"pos": [bg.global_position.x, bg.global_position.z],
				"items": (bg.get("items") as Dictionary).duplicate(),
			})
	var psave: Dictionary = player.get_save_data()
	if active_region_id != 0:
		# 在局部地图里存档：玩家位置记回营地入口点，避免下次读档掉进虚空
		psave["pos"] = [_region_return_pos.x, 0.0, _region_return_pos.z]
	var d := {
		"version": 1,
		"saved_at": Time.get_datetime_string_from_system(),
		"playtime": _play_secs,
		"kills": kills,
		"player": psave,
		"crates": crates_state,
		"stations": st_state,
		"buildings": b_state,
		"bags": bags,
		"campfire_lit": fog_campfire_lit,
		"world_regions": world_regions.to_save() if world_regions != null else {},
	}
	return d


func _apply_save(d: Dictionary) -> bool:
	if player == null or not d.has("player"):
		return false
	# 补给箱（已搜刮状态）
	var cs: Array = d.get("crates", [])
	for i in mini(cs.size(), _crates.size()):
		var cr = _crates[i]
		if cr == null or not is_instance_valid(cr):
			continue
		var want := bool((cs[i] as Dictionary).get("looted", false))
		if want and not bool(cr.looted):
			cr.looted = true
			cr.search_p = 1.0
			cr.lid_open = true
			if cr.lid != null:
				cr.lid.rotation.x = 1.85
	# 工作台等级与制作队列
	var ss: Dictionary = d.get("stations", {})
	for k in ss.keys():
		if not _stations_by_kind.has(k):
			continue
		var st = _stations_by_kind[k]
		if st == null or not is_instance_valid(st):
			continue
		var sd: Dictionary = ss[k]
		st.level = clampi(int(sd.get("level", 1)), 1, int(StationData.MAX_LEVEL))
		st.queue = (sd.get("queue", []) as Array).duplicate(true)
		st.set_working(not st.queue.is_empty())
	# 家园建筑
	if build_sys != null:
		build_sys.apply_save_data(d.get("buildings", []))
	fog_campfire_lit = bool(d.get("campfire_lit", false))
	# v0.89 世界地图划区数据（区域列表随存档保存；读档总是回到营地大地图，局部地图按区域按需重建）
	if world_regions != null and d.has("world_regions"):
		world_regions.from_save(d.get("world_regions", {}))
		if hud != null:
			hud.world_ref = world_regions
	if active_region_id != 0:
		_enter_region(0)
	_near_unlit_fire = null
	fog_hint_stage = 0
	# 死亡掉落背包
	for bg in _death_bags:
		if bg != null and is_instance_valid(bg):
			bg.queue_free()
	_death_bags.clear()
	var bags: Array = d.get("bags", [])
	for i in bags.size():
		var bd: Dictionary = bags[i]
		var bp: Array = bd.get("pos", [0.0, 0.0])
		_spawn_death_bag(Vector3(float(bp[0]), 0.0, float(bp[1])), bd.get("items", {}), i)
	kills = int(d.get("kills", 0))
	_play_secs = float(d.get("playtime", 0.0))
	_respawn_t = -1.0
	player.apply_save_data(d["player"])
	_cam_pos = player.global_position + CAM_OFFSET
	return true


func save_now(path_override: String = "", silent: bool = true) -> bool:
	if player == null:
		return false
	var path := _save_file if path_override == "" else path_override
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		if hud != null and not silent:
			hud.show_toast("存档失败：无法写入 " + path)
		return false
	f.store_string(JSON.stringify(_collect_save(), "\t", false))
	f.close()
	if hud != null and not silent:
		hud.show_toast("已存档：家园 / 背包 / 装备 / 等级 / 位置")
	return true


func load_now(silent: bool = true, path_override: String = "") -> bool:
	var path := _save_file if path_override == "" else path_override
	if not FileAccess.file_exists(path):
		if hud != null and not silent:
			hud.show_toast("没有找到存档")
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("player"):
		if hud != null:
			hud.show_toast("存档损坏，已忽略")
		return false
	var ok := _apply_save(parsed)
	if ok and hud != null and not silent:
		hud.show_toast("已读档：回到上次存档（家园 / 背包 / 装备 / 等级 / 位置）")
	return ok


func _update_normal_save(delta: float) -> void:
	_play_secs += delta
	_save_timer += delta
	if _save_timer >= 15.0:
		_save_timer = 0.0
		if player != null and not player.dead:
			save_now("", true)
	if player != null and not player.demo_control:
		if _bkey_just(KEY_F5, "f5"):
			save_now("", false)
		if _bkey_just(KEY_F9, "f9"):
			load_now(false)


func _on_player_died() -> void:
	if player == null:
		return
	if hud != null:
		if hud.bag_open:
			hud.close_bag()
		if hud.attr_open:
			hud.close_attr()
		if hud.station_open and hud.has_method("close_station"):
			hud.close_station()
	_close_loot_window()
	_clear_interact()
	_drop_death_bag()
	_respawn_t = 1.8
	if hud != null:
		var msg := "你倒下了… 背包掉落在原地（小地图棕点），在营地醒来后回去捡"
		hud.show_toast(msg)
		hud.push_pickup("死亡掉落：背包物品留在原地", Color(1.0, 0.62, 0.42))
	if _normal_play:
		save_now("", true)


func _drop_death_bag() -> Node3D:
	var items := {}
	for k in player.inv.keys():
		var n := int(player.inv[k])
		if n > 0:
			items[String(k)] = n
	for k in player.inv.keys():
		player.inv[k] = 0
	var ra := 0
	if player.model != null:
		ra = int(player.model.reserve_ammo.get("ammo", 0))
		if ra > 0:
			player.model.reserve_ammo["ammo"] = 0
			items["ammo"] = int(items.get("ammo", 0)) + ra
	player.inv_changed.emit(player.inv)
	if items.is_empty():
		return null
	# 死亡包落在尸体右手侧 0.65m，俯视角能看见（不压在身子底下）
	var rt := Vector3(-player.facing.z, 0.0, player.facing.x)
	if rt.length() < 0.01:
		rt = Vector3(1.0, 0.0, 0.0)
	rt = rt.normalized()
	var bp: Vector3 = player.global_position + rt * 0.65
	return _spawn_death_bag(bp, items, int(_play_secs * 7.0))


func _spawn_death_bag(pos: Vector3, items: Dictionary, seed_v: int = 0) -> Node3D:
	var b: Node3D = LootBagScript.new()
	add_child(b)
	b.global_position = Vector3(pos.x, 0.0, pos.z)
	b.setup(items, seed_v)
	_death_bags.append(b)
	if hud != null:
		hud.bags_ref = _death_bags
	return b


func _item_cn(id: String) -> String:
	if Player3D.BAG_ITEM_DEFS.has(id):
		return String(Player3D.BAG_ITEM_DEFS[id]["name"])
	return String(Player3D.ITEM_NAMES.get(id, id))


func _pickup_death_bag(bg: Node3D) -> void:
	if bg == null or not is_instance_valid(bg):
		return
	var items: Dictionary = bg.get("items")
	var parts := PackedStringArray()
	for k in items.keys():
		var n := int(items[k])
		player.add_item(String(k), n)
		parts.append("%s×%d" % [_item_cn(String(k)), n])
	_death_bags.erase(bg)
	bg.pickup()
	if hud != null:
		hud.show_toast("已回收死亡掉落的背包：" + "、".join(parts))
		hud.push_pickup("回收掉落：" + "、".join(parts), Color(0.98, 0.76, 0.46))
	if _sfx_pick != null:
		_sfx_pick.play()
	FX3D.burst(self, player.global_position + Vector3(0.0, 0.6, 0.0), Color(0.98, 0.78, 0.46), 16, 2.6, 0.045, 0.5, -8.0, Vector3(0.0, 1.8, 0.0), 70.0)
	if _normal_play:
		save_now("", true)


func _respawn_after_death() -> void:
	if player == null:
		return
	var camp_pos := Vector3(0.0, 0.0, 0.0)
	player.revive(camp_pos)
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	_cam_pos = camp_pos + CAM_OFFSET
	if hud != null:
		hud.show_toast("在营地醒来：生命已回满，回去把掉落的背包捡回来")
		hud.push_pickup("已在营地重生", Color(0.62, 0.92, 1.0))
	if _normal_play:
		save_now("", true)


func _update_death(delta: float) -> void:
	if _respawn_t >= 0.0:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			_respawn_t = -1.0
			_respawn_after_death()
	if player == null or player.hp <= 0.0 or player.dead or _death_bags.is_empty():
		return
	# 回收死亡掉落背包：走近 1.5m 自动捡回
	var near_bag: Node3D = null
	var near_d := 1.5
	for bg in _death_bags:
		if bg == null or not is_instance_valid(bg) or bool(bg.get("picked")):
			continue
		var d := Vector2(bg.global_position.x - player.global_position.x, bg.global_position.z - player.global_position.z).length()
		if d <= near_d:
			near_d = d
			near_bag = bg
	if near_bag != null:
		_pickup_death_bag(near_bag)
	elif hud != null and near_d <= 5.0 and hud.prompt == "":
		hud.prompt = "走近回收死亡掉落的背包"


# ———————————————— v0.84 存档读档无头测试（--savetest） ————————————————
func _run_save_test() -> void:
	for i in 8:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	var path := "/tmp/zombie3d_savetest.json"
	if _save_file != "user://zombie3d_save.json":
		path = _save_file
	_setup_stations()
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	var bs = build_sys
	# ——— 1) 写一套可核对的游玩状态 ———
	player.global_position = Vector3(5.5, 0.0, -6.25)
	player.yaw = 0.9
	player.rotation.y = 0.9
	player.facing = Vector3(-sin(0.9), 0.0, -cos(0.9))
	player.hp = 63.0
	player.satiety = 41.5
	player.health_val = 72.0
	player.prof_exp = {"combat": 180, "craft": 65, "gather": 240}
	for k in player.inv.keys():
		player.inv[k] = 0
	var inv_set := {"wood": 7, "stone": 3, "cloth": 5, "parts": 4, "bandage": 2, "food": 1, "crystal": 2}
	for k in inv_set.keys():
		player.inv[k] = int(inv_set[k])
	player.bag_order = ["wood", "cloth", "bandage", "food", "stone", "parts", "crystal"]
	player.wep_slots = ["machete", "uzi"]
	player.wep_slot = 1
	player.weapon_dur["machete"] = 41.0
	player.weapon_dur["crowbar"] = 77.0
	player.weapon_broken.clear()
	player.weapon_broken["crowbar"] = true
	player.gear_owned = {"hemp_shorts": true, "hemp_vest": true}
	player.gear_on = {"vest": "hemp_vest", "shorts": "hemp_shorts"}
	player.model.set_gear("vest", "hemp_vest")
	player.model.set_gear("shorts", "hemp_shorts")
	player.model.reserve_ammo["ammo"] = 137
	player.model.mag_ammo["uzi"] = 19
	player.model.equip_weapon("uzi")
	var c2 = _crates[2]
	c2.looted = true
	c2.search_p = 1.0
	c2.lid_open = true
	var stg = _stations_by_kind["gear"]
	stg.level = 2
	stg.queue = [{"idx": 5, "k": 2, "d": 1, "t": 0.4, "total": 2.25}]
	player.global_position = Vector3(13.0, 0.0, 15.2)
	await get_tree().physics_frame
	var bw1: bool = bs.do_build("wall", Vector3(13.0, 0.0, 14.0), true)
	var bw2: bool = bs.do_build("door", Vector3(13.0, 0.0, 16.0), true)
	var wp = bs.pieces.get("e:h:6,7", null)
	if wp != null:
		player.add_item("wood", 50)
		player.add_item("stone", 50)
		bs.do_upgrade(wp)
	var saved_n: int = bs.piece_count()
	var wall_hp: float = float(wp.hp) if wp != null else 0.0
	player.inv["wood"] = 7
	player.inv["stone"] = 3
	player.global_position = Vector3(5.5, 0.0, -6.25)
	player.yaw = 0.9
	player.rotation.y = 0.9
	player.facing = Vector3(-sin(0.9), 0.0, -cos(0.9))
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var save_ok: bool = save_now(path, true)
	check.call("save_file_written", save_ok and FileAccess.file_exists(path) and bw1 and bw2)
	# ——— 2) 打乱全部状态后读档 ———
	player.hp = 12.0
	player.satiety = 99.0
	player.health_val = 11.0
	player.prof_exp = {"combat": 0, "craft": 0, "gather": 0}
	for k in player.inv.keys():
		player.inv[k] = 0
	player.wep_slots = ["machete", "rifle"]
	player.wep_slot = 0
	player.weapon_dur["machete"] = 80.0
	player.weapon_broken.clear()
	player.gear_owned = {"hemp_shorts": false, "hemp_vest": false}
	player.gear_on = {"vest": "", "shorts": ""}
	player.model.set_gear("vest", "")
	player.model.set_gear("shorts", "")
	player.model.reserve_ammo["ammo"] = 300
	player.model.mag_ammo["uzi"] = 32
	player.model.equip_weapon("machete")
	player.global_position = Vector3(0.0, 0.0, 0.0)
	c2.looted = false
	c2.search_p = 0.0
	c2.lid_open = false
	stg.level = 1
	stg.queue.clear()
	bs.apply_save_data([])
	var reset_ok: bool = bs.piece_count() == 0 and not c2.looted and int(stg.level) == 1
	var load_ok: bool = load_now(true, path)
	check.call("reset_then_load", reset_ok and load_ok)
	check.call("player_pos_yaw", player.global_position.distance_to(Vector3(5.5, 0.0, -6.25)) < 0.02 and absf(player.yaw - 0.9) < 0.01)
	check.call("player_vitals", absf(player.hp - 63.0) < 0.05 and absf(player.satiety - 41.5) < 0.1 and absf(player.health_val - 72.0) < 0.05)
	check.call("prof_exp", int(player.prof_exp["combat"]) == 180 and int(player.prof_exp["craft"]) == 65 and int(player.prof_exp["gather"]) == 240)
	check.call("inv", int(player.inv.get("wood", 0)) == 7 and int(player.inv.get("cloth", 0)) == 5 and int(player.model.reserve_ammo.get("ammo", 0)) == 137 and int(player.inv.get("crystal", 0)) == 2 and int(player.inv.get("parts", 0)) == 4 and int(player.inv.get("bandage", 0)) == 2)
	check.call("weapons", String(player.wep_slots[0]) == "machete" and String(player.wep_slots[1]) == "uzi" and int(player.wep_slot) == 1 and (player.model == null or player.model.weapon_kind == "uzi"))
	check.call("weapon_dur_broken", absf(float(player.weapon_dur.get("machete", 0.0)) - 41.0) < 0.01 and bool(player.weapon_broken.get("crowbar", false)) and absf(float(player.weapon_dur.get("crowbar", 0.0)) - 77.0) < 0.01)
	check.call("gear_state", bool(player.gear_owned.get("hemp_vest", false)) and bool(player.gear_owned.get("hemp_shorts", false)) and String(player.gear_on.get("vest", "")) == "hemp_vest" and String(player.gear_on.get("shorts", "")) == "hemp_shorts")
	check.call("ammo_state", int(player.model.reserve_ammo.get("ammo", 0)) == 137 and int(player.model.mag_ammo.get("uzi", 0)) == 19)
	check.call("crate_looted", bool(c2.looted) and bool(c2.lid_open) and not bool(_crates[0].looted))
	check.call("station_state", int(stg.level) == 2 and stg.queue.size() == 1 and int(stg.queue[0].get("idx", -1)) == 5 and int(stg.queue[0].get("k", 0)) == 2)
	var wp2 = bs.pieces.get("e:h:6,7", null)
	check.call("buildings_restored", bs.piece_count() == saved_n and bs.pieces.has("e:h:6,7") and bs.pieces.has("e:h:6,8") and wp2 != null and int(wp2.tier) == 2 and absf(float(wp2.hp) - wall_hp) < 0.1)
	# ——— 3) 死亡：掉落背包 → 营地重生 → 存读档保留袋子 → 走近回收 ———
	player.global_position = Vector3(8.0, 0.0, -4.0)
	await get_tree().physics_frame
	var death_pos: Vector3 = player.global_position
	player.take_damage(999.0)
	await get_tree().physics_frame
	var bag_ok: bool = player.dead and _death_bags.size() == 1
	var bag = _death_bags[0] if _death_bags.size() > 0 else null
	var bag_items: Dictionary = bag.get("items") if bag != null else {}
	check.call("death_drops_bag", bag_ok and int(bag_items.get("wood", 0)) == 7 and int(bag_items.get("bandage", 0)) == 2 and int(bag_items.get("ammo", 0)) == 137 and int(player.model.reserve_ammo.get("ammo", 1)) == 0 and bag != null and Vector2(bag.global_position.x - death_pos.x, bag.global_position.z - death_pos.z).length() < 0.9)
	var cleared := player.model != null and int(player.model.reserve_ammo.get("ammo", 1)) == 0
	for k in ["wood", "cloth", "bandage", "food", "parts", "stone", "crystal"]:
		if int(player.inv.get(k, 0)) != 0:
			cleared = false
	check.call("death_clears_bag", cleared and bool(player.gear_owned.get("hemp_vest", false)))
	for i in 130:
		await get_tree().physics_frame
	check.call("respawn_at_camp", not player.dead and absf(player.hp - 100.0) < 0.05 and player.global_position.distance_to(Vector3.ZERO) < 0.3 and _death_bags.size() == 1)
	# 存一次（此时人物在营地、掉落袋在原死亡点）
	var save2: bool = save_now(path, true)
	for k in player.inv.keys():
		player.inv[k] = 0
	for b in _death_bags.duplicate():
		if b != null and is_instance_valid(b):
			b.queue_free()
	_death_bags.clear()
	var load2: bool = load_now(true, path)
	await get_tree().physics_frame
	var bag_after = _death_bags[0] if _death_bags.size() > 0 else null
	check.call("bag_persisted", save2 and load2 and _death_bags.size() == 1 and bag_after != null and Vector2(bag_after.global_position.x - death_pos.x, bag_after.global_position.z - death_pos.z).length() < 0.9 and absf(player.hp - 100.0) < 0.05 and player.global_position.distance_to(Vector3.ZERO) < 0.3)
	# 走到死亡包旁自动回收
	player.global_position = Vector3(bag_after.global_position.x, 0.0, bag_after.global_position.z - 0.8) if bag_after != null else death_pos
	for i in 5:
		await get_tree().physics_frame
	check.call("bag_recovered", _death_bags.is_empty() and int(player.inv.get("wood", 0)) == 7 and int(player.inv.get("cloth", 0)) == 5 and int(player.inv.get("bandage", 0)) == 2 and int(player.inv.get("food", 0)) == 1 and int(player.inv.get("crystal", 0)) == 2)
	check.call("recover_keeps_equip", String(player.gear_on.get("vest", "")) == "hemp_vest" and String(player.wep_slots[1]) == "uzi" and int(player.model.reserve_ammo.get("ammo", 0)) == 137 and int(player.model.mag_ammo.get("uzi", 0)) == 19)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	print("SAVETEST_RESULT pass=%d fail=%d items=%s" % [int(cnts["pass"]), int(cnts["fail"]), ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


# ———————————————— v0.84 存档读档 + 死亡回收 正式俯视角演示（--savedemo） ————————————————
func _setup_savedemo() -> void:
	player.demo_control = false
	player.global_position = Vector3(2.4, 0.0, 1.4)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = PI
	player.rotation.y = PI
	player.facing = Vector3(0.0, 0.0, 1.0)
	player.model.equip_weapon("machete")
	player.model.set_gun_aim(false)
	player.hp = player.MAX_HP
	player.hp_changed.emit(player.hp, player.MAX_HP)
	player.satiety = 74.0
	player.health_val = 88.0
	player.prof_exp = {"combat": 180, "craft": 65, "gather": 240}
	player.gear_owned = {"hemp_shorts": true, "hemp_vest": true}
	player.gear_on = {"vest": "hemp_vest", "shorts": "hemp_shorts"}
	player.model.set_gear("vest", "hemp_vest")
	player.model.set_gear("shorts", "hemp_shorts")
	for k in player.inv.keys():
		player.inv[k] = 0
	var inv_set := {"wood": 8, "cloth": 5, "parts": 4, "bandage": 2, "food": 1}
	for k in inv_set.keys():
		player.inv[k] = int(inv_set[k])
	player.bag_order = ["cloth", "wood", "parts", "bandage", "food"]
	player.wep_slots = ["machete", "uzi"]
	player.wep_slot = 0
	player.model.equip_weapon("machete")
	player.model.reserve_ammo["ammo"] = 20
	player.inv_changed.emit(player.inv)
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z) and (z as Node3D).global_position.distance_to(player.global_position) < 30.0:
			z.queue_free()
	_sd_t = 0.0
	_sd_step = 0
	_sd_done = false
	_cam_pos = player.global_position + CAM_OFFSET
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.show_toast("① 背包里带着：木材×8 / 布料×5 / 零件×4 / 绷带×2 / 罐头×1 / 弹药×20（小地图暂无掉落包）")


func _run_savedemo(delta: float) -> void:
	_sd_t += delta
	match _sd_step:
		0:
			if _sd_t >= 1.8:
				_sd_t = 0.0
				_sd_step = 1
				player.take_damage(999.0)
				if hud != null:
					hud.show_toast("② 被丧尸扑倒：人物倒地，背包物品全部掉在尸体旁（小地图出现棕点）")
		1:
			if _sd_t >= 2.3:
				_sd_t = 0.0
				_sd_step = 2
				if hud != null:
					hud.show_toast("③ 在营地醒来（生命回满）：死亡包留在原地，小地图棕点标着位置")
		2:
			if _sd_t >= 1.7:
				_sd_t = 0.0
				_sd_step = 3
				var bg = _death_bags[0] if _death_bags.size() > 0 else null
				if bg != null:
					player.global_position = Vector3(bg.global_position.x, 0.0, bg.global_position.z + 3.3)
					player.yaw = 0.0
					player.rotation.y = 0.0
					player.facing = Vector3(0.0, 0.0, -1.0)
					player.reset_motion()
					_cam_pos = player.global_position + CAM_OFFSET
				if hud != null:
					hud.show_toast("走回棕点位置：靠近掉落背包会自动回收")
					hud.move_vec = Vector2(0.0, -0.9)
		3:
			if _death_bags.is_empty():
				if hud != null:
					hud.move_vec = Vector2.ZERO
				_sd_t = 0.0
				_sd_step = 4
				if hud != null:
					hud.show_toast("④ 走近掉落背包自动回收：木材×8 / 布料×5 / 零件×4 / 绷带×2 / 罐头×1 / 弹药×20 全部回到背包")
		4:
			if _sd_t >= 2.8 and not _sd_done:
				_sd_done = true
				if hud != null:
					hud.move_vec = Vector2.ZERO
				var sp := "/tmp/zombie3d_savedemo.json"
				var ok: bool = save_now(sp, true)
				print("SAVEDEMO_DONE saved=%s" % str(ok))


# ———————————————— v0.85 噪音值玩法（照 2D 版《废土孤影》v1.36 搬回来） ————————————————
func _setup_noise() -> void:
	if player != null and not player.noise_changed.is_connected(_on_noise_changed):
		player.noise_changed.connect(_on_noise_changed)
	if hud != null:
		hud.set_noise(0.0, 0, Player3D.NOISE_T1, Player3D.NOISE_T2, Player3D.NOISE_T3)


func _noise_gameplay_on() -> bool:
	# 只有正常游玩和噪音演示/测试才会真去吸引/叫来丧尸；其它演示模式只显示 HUD 三格
	return _normal_play or noisedemo_mode or noisetest_mode


func _on_noise_changed(n: float, tier: int) -> void:
	if hud != null:
		hud.set_noise(n, tier, Player3D.NOISE_T1, Player3D.NOISE_T2, Player3D.NOISE_T3)
	if not _noise_gameplay_on():
		return
	if n < Player3D.NOISE_QUIET:
		_noise_fired = 0          # 彻底安静下来：这一轮结束，档位重新武装
		return
	if tier <= _noise_fired:
		return
	_noise_fired = tier           # 升档（1→2→3 每一档只触发一次）
	_trigger_noise_tier(tier)


func _trigger_noise_tier(tier: int) -> void:
	if player == null or player.dead:
		return
	var pos: Vector3 = player.global_position
	var radius: float = float(NOISE_HEAR[clampi(tier, 1, 3)])
	# ① 传播半径内、此刻没在贴脸打的丧尸：听见了，过来查看
	var heard := 0
	for z in get_tree().get_nodes_in_group("zombies"):
		if not is_instance_valid(z) or bool(z.get("dead")):
			continue
		if z.get("_swing_t") == null or float(z.get("_swing_t")) >= 0.0 or float(z.get("_stag_t")) > 0.0:
			continue
		if String(z.get("state")) == "feed":
			continue
		var zp: Vector3 = (z as Node3D).global_position
		var dz: float = Vector3(zp.x - pos.x, 0.0, zp.z - pos.z).length()
		if dz <= radius and z.has_method("hear"):
			z.hear(pos, tier >= 3)
			heard += 1
	noise_events += 1
	# ② 这一档额外从远处叫来几只（0 = 只有附近的被吸引）；营地里（家园）不凭空刷，只剩附近已经有的听见了过来
	var home_quiet: bool = Vector2(pos.x, pos.z).distance_to(WorldMap3D.CAMP_C) <= WorldMap3D.CAMP_R
	var want: int = int(NOISE_HORDE_SPAWN[clampi(tier, 1, 3)])
	var spawned := 0
	if want > 0 and not home_quiet:
		spawned = _spawn_noise_horde(want, pos, radius)
	if noisetest_mode or noisedemo_mode:
		print("[noise] tier=%d heard=%d spawned=%d home_quiet=%s noise=%.1f" % [tier, heard, spawned, str(home_quiet), player.noise])
	var msg := ""
	match tier:
		1:
			msg = "一档噪音：有动静"
			if heard > 0:
				msg += "，%d 只丧尸听见了" % heard
			if hud != null:
				hud.show_toast(msg)
		2:
			if home_quiet:
				if heard > 0:
					msg = "二档噪音：声音传远了，%d 只丧尸循声摸过来" % heard
				else:
					msg = "二档噪音：声音传远了（营地里没有会应声的丧尸）"
			else:
				msg = "二档噪音：声音传远了，%d 只丧尸循声摸过来" % spawned
			if hud != null:
				hud.show_toast(msg)
		3:
			if not home_quiet:
				msg = "三档噪音：尸潮来了！（%d 只）" % spawned
			elif heard > 0:
				msg = "三档噪音：动静闹大了，附近 %d 只丧尸扑了过来！" % heard
			else:
				msg = "三档噪音：动静闹大了（营地里没有会应声的丧尸）"
			if hud != null:
				hud.show_toast(msg)


func _spawn_noise_horde(want: int, pos: Vector3, radius: float) -> int:
	# 在传播半径外 1~6m 撒一圈（玩家视野外），叫它们循声直扑；避开河面（z > 48）和地图边界
	var n := 0
	var tries := 0
	while n < want and tries < want * 8:
		tries += 1
		var ang := rng.randf_range(0.0, TAU)
		var dist_r := radius + rng.randf_range(1.0, 6.0)
		var sp := Vector3(pos.x + cos(ang) * dist_r, 0.0, pos.z + sin(ang) * dist_r)
		if sp.z > 46.0 or absf(sp.x) > 60.0 or absf(sp.z) > 60.0:
			continue
		if Vector2(sp.x, sp.z).distance_to(WorldMap3D.CAMP_C) <= WorldMap3D.CAMP_R:
			continue
		var z := spawn_zombie("walker", sp, false)
		if z != null:
			z.hear(pos, true)
			n += 1
	return n


# ———————————————— v0.85 噪音值无头测试（--noisetest） ————————————————
func _run_noise_test() -> void:
	for i in 8:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	# 1) 常量与档位阈值（2D v1.36 配平：上限 150 / 50 / 90 / 135 / 安静 10 / 回落 4.5）
	check.call("consts", is_equal_approx(Player3D.NOISE_MAX, 150.0) and is_equal_approx(Player3D.NOISE_T1, 50.0) and is_equal_approx(Player3D.NOISE_T2, 90.0) and is_equal_approx(Player3D.NOISE_T3, 135.0) and is_equal_approx(Player3D.NOISE_QUIET, 10.0) and is_equal_approx(Player3D.NOISE_DECAY, 4.5))
	check.call("gains", is_equal_approx(float(Player3D.NOISE_GAIN["axe"]), 9.0) and is_equal_approx(float(Player3D.NOISE_GAIN["pick"]), 10.0) and is_equal_approx(float(Player3D.NOISE_GAIN["hand"]), 1.0) and is_equal_approx(float(Player3D.NOISE_GAIN["swing_hit"]), 6.0))
	check.call("tiers_threshold", player.noise_tier() == 0)
	player.noise = 49.0
	check.call("tier0_below50", player.noise_tier() == 0)
	player.noise = 50.0
	check.call("tier1_at50", player.noise_tier() == 1)
	player.noise = 90.0
	check.call("tier2_at90", player.noise_tier() == 2)
	player.noise = 135.0
	check.call("tier3_at135", player.noise_tier() == 3)
	# 2) 加噪倍率（噪音系数属性默认 1.0）+ 上限钳制
	player.noise = 0.0
	player.add_noise(60.0)
	check.call("add_noise_60", is_equal_approx(player.noise, 60.0) and player.noise_tier() == 1)
	check.call("hud_noise_synced", hud != null and is_equal_approx(hud.noise_v, 60.0) and int(hud.noise_tier_v) == 1)
	player.add_noise(500.0)
	check.call("clamp_max", is_equal_approx(player.noise, 150.0) and player.noise_tier() == 3)
	# 3) 回落：1 秒掉 4.5（固定 60fps 跑 60 帧）
	player.noise = 50.0
	player.noise_changed.emit(50.0, 1)
	for i in 60:
		await get_tree().physics_frame
	check.call("decay_4_5_per_s", absf(player.noise - 45.5) < 0.35)
	# 4) 升档触发一次 + 安静到 10 以下重新武装（直接调回调，不依赖真实丧尸）
	player.noise = 0.0
	player.noise_changed.emit(0.0, 0)
	check.call("quiet_rearms", _noise_fired == 0)
	var ev0 := noise_events
	_on_noise_changed(55.0, 1)
	_on_noise_changed(70.0, 1)
	check.call("tier1_once", noise_events == ev0 + 1 and _noise_fired == 1)
	_on_noise_changed(5.0, 0)
	check.call("rearm_below_quiet", _noise_fired == 0)
	# 5) 营地内：只吸引、不刷尸潮
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	await get_tree().physics_frame
	player.global_position = Vector3(0.0, 0.0, -6.0)      # 营地中心
	player.noise = 0.0
	_noise_fired = 0
	_on_noise_changed(95.0, 2)
	await get_tree().physics_frame
	check.call("home_no_spawn", get_tree().get_nodes_in_group("zombies").size() == 0)
	# 6) 营地外：一档只吸引附近听见的（不刷）；二档叫来 2 只；三档叫来 6 只（各自循声 investigate）
	player.global_position = Vector3(-30.0, 0.0, -24.0)   # 林地边（离营地 >18m，离河/边界够远）
	player.noise = 0.0
	_noise_fired = 0
	var z_near := spawn_zombie("walker", Vector3(-24.0, 0.0, -24.0), false)   # 6m 内，一档传播 12m 内
	z_near.player = player
	z_near.aggro_range = 2.5      # 自己看不见玩家（6m > 2.5m），只能靠听见噪音过来
	await get_tree().physics_frame
	z_near.force_chase = false
	z_near.state = "idle"
	var ev1 := noise_events
	_on_noise_changed(55.0, 1)
	await get_tree().physics_frame
	var zc1: int = get_tree().get_nodes_in_group("zombies").size()
	check.call("tier1_attracts_no_spawn", noise_events == ev1 + 1 and zc1 == 1 and z_near.investigating and z_near.state == "investigate")
	var d0: float = z_near.global_position.distance_to(player.global_position)
	for i in 30:
		await get_tree().physics_frame
	var d1: float = z_near.global_position.distance_to(player.global_position)
	check.call("heard_walks_to_noise", d1 < d0 - 0.15)
	# 让这只别干扰计数
	z_near.queue_free()
	await get_tree().physics_frame
	player.noise = 0.0
	_on_noise_changed(0.0, 0)
	_on_noise_changed(95.0, 2)
	await get_tree().physics_frame
	var zs2: Array = get_tree().get_nodes_in_group("zombies")
	var ring_ok := zs2.size() == 2
	for z in zs2:
		var dd: float = Vector2((z as Node3D).global_position.x - player.global_position.x, (z as Node3D).global_position.z - player.global_position.z).length()
		if dd < 20.5 or dd > 28.0 or not z.investigating or not z._horde_speed:
			ring_ok = false
	check.call("tier2_spawns_2_far", ring_ok)
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	await get_tree().physics_frame
	player.noise = 0.0
	_on_noise_changed(0.0, 0)
	_on_noise_changed(140.0, 3)
	await get_tree().physics_frame
	var zs3: Array = get_tree().get_nodes_in_group("zombies")
	check.call("tier3_spawns_6_horde", zs3.size() == 6)
	# 7) 各动作噪音：真实砍树/挖矿/挥空/受伤/开枪（数值按表）
	player.global_position = Vector3(30.0, 0.0, 0.0)
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	for r in get_tree().get_nodes_in_group("resources"):
		if (r as Node3D).global_position.distance_to(player.global_position) < 4.0:
			r.queue_free()
	await get_tree().physics_frame
	player.noise = 0.0
	player.model.equip_weapon("machete")
	player.model.set_gun_aim(false)
	player.take_damage(10.0)
	check.call("hurt_adds_4", is_equal_approx(player.noise, float(Player3D.NOISE_GAIN["hurt"])))
	player.noise = 0.0
	player._do_hit()
	check.call("miss_adds_5", is_equal_approx(player.noise, float(Player3D.NOISE_GAIN["swing_miss"])))
	player.noise = 0.0
	player._hurt_cd = 0.0
	player.hp = player.MAX_HP
	# 砍树：在正前方 1.0m 放一棵树，挥两下 → 每下 +9
	var tr: ResourceNode3D = _spawn_tree(player.global_position + Vector3(0.0, 0.0, -1.0), 7)
	await get_tree().physics_frame
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.model.equip_weapon("stone_axe")
	player._do_hit()
	var n1: float = player.noise
	player._do_hit()
	check.call("chop_tree_adds_9", is_equal_approx(n1, 9.0) and is_equal_approx(player.noise, 18.0))
	# 采麻：徒手 +1
	player.noise = 0.0
	player.model.equip_weapon("unarmed")
	var hp_hemp: ResourceNode3D = _spawn_hemp(player.global_position + Vector3(0.0, 0.0, -1.0), 9)
	await get_tree().physics_frame
	player._do_hit()
	check.call("pluck_hemp_adds_1", is_equal_approx(player.noise, 1.0))
	# 开枪：uzi 一枪 +13（需要备弹/弹匣/瞄准 & 冷却，直接调真实开火链路）
	player.noise = 0.0
	player.model.equip_weapon("uzi")
	player.model.set_gun_aim(true)
	player.model.mag_ammo["uzi"] = 30
	for i in 30:
		await get_tree().physics_frame
	player.noise = 0.0
	player._update_gun_fire(0.016)
	check.call("gunshot_uzi_adds_13", is_equal_approx(player.noise, 13.0))
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	await get_tree().physics_frame
	print("NOISETEST_RESULT pass=%d fail=%d items=%s" % [int(cnts["pass"]), int(cnts["fail"]), ",".join(results)])
	get_tree().quit(0 if int(cnts["fail"]) == 0 else 1)


# ———————————————— v0.85 噪音值 正式俯视角演示（--noisedemo） ————————————————
func _setup_noisedemo() -> void:
	player.demo_control = false
	player.global_position = Vector3(30.0, 0.0, -38.0)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.hp = player.MAX_HP
	player.hp_changed.emit(player.hp, player.MAX_HP)
	player.satiety = 78.0
	player.health_val = 96.0
	player.noise = 0.0
	_noise_fired = 0
	player.noise_changed.emit(0.0, 0)
	player.model.set_gun_aim(false)
	player.model.equip_weapon("stone_pickaxe")
	player.gear_owned = {"hemp_shorts": true, "hemp_vest": true}
	player.gear_on = {"vest": "hemp_vest", "shorts": "hemp_shorts"}
	player.model.set_gear("vest", "hemp_vest")
	player.model.set_gear("shorts", "hemp_shorts")
	for k in player.inv.keys():
		player.inv[k] = 0
	player.inv_changed.emit(player.inv)
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	for r in get_tree().get_nodes_in_group("resources"):
		if (r as Node3D).global_position.distance_to(player.global_position) < 12.0:
			r.queue_free()
	# 眼前两块矿（每块 5 下 × 10 = 50 噪音）：第一块正好顶到一档，第二块顶到二档
	var s1: int = int(_play_secs * 13.0) + 3
	_spawn_rock(player.global_position + Vector3(0.0, 0.0, -1.65), s1, 0.82)
	_spawn_rock(player.global_position + Vector3(0.95, 0.0, -1.95), s1 + 1, 0.82)
	_spawn_rock(player.global_position + Vector3(-0.92, 0.0, -1.95), s1 + 2, 0.82)
	# 9.5m 外站一只没察觉的丧尸（感知调成 2.6m，免得自己先过来）：一档噪声（传播 12m）会把它喊过来查看
	var z := spawn_zombie("walker", player.global_position + Vector3(-9.5, 0.0, 1.2), false)
	if z != null:
		z.aggro_range = 2.6
		z.state = "idle"
	_nd_t = 0.0
	_nd_step = 0
	_nd_done = false
	_cam_pos = player.global_position + CAM_OFFSET
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.show_toast("挖矿每下 +10 噪音：攒到一档 50 就会引来附近丧尸（血条右侧三格）")
		hud._touch_down(0, hud._fire_c())


func _run_noisedemo(delta: float) -> void:
	_nd_t += delta
	match _nd_step:
		0:
			if (_noise_fired >= 2 and _nd_t >= 1.0) or _nd_t >= 14.0:
				_nd_t = 0.0
				_nd_step = 1
				if hud != null:
					hud._touch_up(0)
					hud.show_toast("停手后噪音每秒回落 4.5；安静到 10 以下这一轮才重新计档")
		1:
			if _nd_t >= 3.0 and not _nd_done:
				_nd_done = true
				print("NOISEDEMO_DONE t=%.2f noise=%.1f events=%d fired=%d stone=%d" % [_play_secs, player.noise, noise_events, _noise_fired, int(player.inv.get("stone", 0))])




# ———————————————— v0.88 迷雾系统（全局覆盖，无移动雾带；野外有雾、家园无雾；开局家园也有雾，点燃第一座篝火后驱散） ————————————————
const FOG_OUTER_R := 30.0          # 离家园中心超过 30m 进入「浓雾」
const FOG_FIRE_NEAR := 3.4         # 离已点燃篝火 3.4m 内算「火边」
const FOG_CLEAR_R := 7.0           # v0.88.3 篝火照亮的无雾圆圈半径（圈外是雾）
var _lit_fire_positions: Array = []   # 当前已点燃篝火的世界 xz（传给雾场着色器挖出无雾圆圈）
const FOG_RESIST_CAP := 0.8


func _campfire_scan(pos: Vector3) -> Dictionary:
	var lit_any := false
	var best := 1e9
	var lit_pos: Array = []
	if build_sys != null:
		for k in build_sys.pieces.keys():
			var p = build_sys.pieces[k]
			if p == null or not is_instance_valid(p) or bool(p.get("destroyed")) or p.piece_kind != "campfire":
				continue
			if bool(p.get("campfire_lit")):
				lit_any = true
				lit_pos.append(Vector2(p.global_position.x, p.global_position.z))
				var d: float = Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()
				if d < best:
					best = d
	return {"lit": lit_any, "nearest_fire": best, "lit_pos": lit_pos}


func _tick_fog(delta: float) -> void:
	if player == null or hud == null:
		return
	_fog_hint_cd = maxf(_fog_hint_cd - delta, 0.0)
	# v0.89 生成出来的局部地图离营地很远：当前版本雾只作用于营地所在大地图，局部图内不结算雾症/不铺雾
	if active_region_id != 0:
		fog_campfire_lit = false
		_lit_fire_positions = []
		fog_level_now = 0
		fog_near_fire = false
		if hud != null:
			hud.fog_level_v = 0
		if not player.dead and delta > 0.0 and player.fog_sick > 0.0:
			player.fog_sick = maxf(0.0, player.fog_sick - 1.4 * delta)
		return
	var scan := _campfire_scan(player.global_position)
	fog_campfire_lit = bool(scan["lit"])
	_lit_fire_positions = scan["lit_pos"]
	var pd := Vector2(player.global_position.x, player.global_position.z)
	var dist_camp := pd.distance_to(WorldMap3D.CAMP_C)
	var prev := fog_level_now
	# v0.88.3 篝火照亮圆圈：离最近一座已点燃篝火 ≤7m 的圈内无雾；圈外全是雾（家园里圈外也有雾）
	var in_fire_circle: bool = fog_campfire_lit and float(scan["nearest_fire"]) <= FOG_CLEAR_R
	if in_fire_circle:
		fog_level_now = 0
	elif dist_camp <= FOG_OUTER_R:
		fog_level_now = 2          # 圈外雾线
	else:
		fog_level_now = 3          # 离营地 >30m 的圈外浓雾
	fog_near_fire = fog_campfire_lit and float(scan["nearest_fire"]) <= FOG_FIRE_NEAR
	hud.fog_level_v = fog_level_now
	if delta > 0.0 and prev != fog_level_now and _fog_hint_cd <= 0.0 and not fogdemo_mode:
		_fog_hint_cd = 6.0
		if prev == 0 and fog_level_now >= 2:
			if dist_camp <= WorldMap3D.CAMP_R:
				hud.show_toast("出了篝火照亮的圈 — 家园里圈外也是雾（回火边能退）")
			else:
				hud.show_toast("出了火光的范围就是雾线 — 会慢慢攒迷雾症（回篝火边能退）")
		elif prev == 2 and fog_level_now == 3:
			hud.show_toast("前面是浓雾 — 雾症涨得更快，远处看不太清")
		elif prev >= 2 and fog_level_now == 0:
			hud.show_toast("进了篝火照亮的无雾圈 — 雾症在退")
	# —— 雾症结算（照 2D 版《废土孤影》口径：雾线 1.1/s、浓雾 2.2/s；火边 -9/s；已驱雾家园/薄雾 -1.4/s）——
	if not player.dead:
		var resist: float = clampf(player.get_attr("fog_resist"), 0.0, FOG_RESIST_CAP)
		var relief: float = 1.0 + clampf(player.get_attr("fog_relief"), 0.0, 2.0)
		if delta > 0.0:
			if fog_near_fire:
				if player.fog_sick > 0.0:
					player.fog_sick = maxf(0.0, player.fog_sick - 9.0 * relief * delta)
					if player.fog_sick <= 0.0 and _fog_hint_cd <= 0.0:
						_fog_hint_cd = 5.0
						hud.show_toast("火边暖过来了 — 雾症退了")
				if player.health_val < Player3D.MAX_HEALTH:
					player.health_val = minf(Player3D.MAX_HEALTH, player.health_val + 0.55 * delta)
			elif fog_level_now >= 2:
				var rate: float = 1.1 * float(fog_level_now - 1) * (1.0 - resist)
				player.fog_sick = minf(Player3D.FOG_SICK_MAX, player.fog_sick + rate * delta)
			else:
				if player.fog_sick > 0.0:
					player.fog_sick = maxf(0.0, player.fog_sick - 1.4 * relief * delta)
			# 重度（>=72）：健康在掉、开始缓掉血（不直接弄死，血留 5 兜底）
			if not fog_near_fire and fog_level_now >= 2 and player.fog_sick >= 72.0:
				player.health_val = maxf(0.0, player.health_val - 0.6 * delta)
				if player.hp > 5.0:
					player.hp = maxf(5.0, player.hp - 0.35 * delta)
					player.hp_changed.emit(player.hp, Player3D.MAX_HEALTH)
		# 提示（轻度 30 / 重度 72）
		if not fog_near_fire and fog_level_now >= 2:
			if player.fog_sick >= 30.0 and fog_hint_stage < 1:
				fog_hint_stage = 1
				if not fogdemo_mode:
					hud.show_toast("得了迷雾症（轻度）：咳嗽、发冷 — 去篝火边烤烤，或回已驱雾的家园")
			if player.fog_sick >= 72.0 and fog_hint_stage < 2:
				fog_hint_stage = 2
				hud.show_toast("迷雾症加重（重度）！健康在掉、开始掉血 — 快回篝火边")
		elif player.fog_sick < 10.0:
			fog_hint_stage = 0
	# 雾的视觉（环境雾密度/灰蓝色随所在区域平滑过渡）
	_apply_fog_env(delta)


func _apply_fog_env(delta: float) -> void:
	if _env == null:
		return
	if fog_fx != null:
		fog_fx.mapoverview_active = mapoverview_mode
		var ffocus: Vector3 = player.global_position if player != null else _cam_pos
		fog_fx.set_state(fog_level_now, _lit_fire_positions, ffocus, delta, not mapoverview_mode and active_region_id == 0)
	if mapoverview_mode:
		return
	# v0.88.2 雾的可见部分交给世界空间雾场平面（一片片有边缘的雾团，见 fog_field.gdshader）；
	# 环境深度雾只保留夜色基础薄雾，不再随雾档整屏发白（否则进区域就满屏糊白、看不到雾的边缘）
	var dens := 0.013
	var col := Color(0.085, 0.100, 0.130)
	match fog_level_now:
		2:
			dens = 0.015
			col = Color(0.100, 0.120, 0.160)
		3:
			dens = 0.019
			col = Color(0.125, 0.145, 0.190)
	var k: float = 1.0 if delta <= 0.0 else (1.0 - exp(-2.6 * delta))
	_env.fog_enabled = true
	_env.fog_density = lerpf(_env.fog_density, dens, k)
	_env.fog_light_color = _env.fog_light_color.lerp(col, k)
	_env.fog_light_energy = lerpf(_env.fog_light_energy, 1.0, k)
	_env.fog_sky_affect = lerpf(_env.fog_sky_affect, 0.55, k)


func _update_fire_prompt() -> void:
	_near_unlit_fire = null
	if hud == null or player == null or build_sys == null:
		return
	if hud.bag_open or hud.attr_open or hud.build_open or hud.station_prompt != "" or build_sys.active:
		hud.fire_prompt = ""
		return
	var pf = build_sys.nearest_unlit_campfire(player.global_position, 2.9)
	_near_unlit_fire = pf
	hud.fire_prompt = "点燃篝火" if pf != null else ""


func _light_campfire_near() -> bool:
	if build_sys == null or player == null:
		return false
	var p = _near_unlit_fire
	if p == null or not is_instance_valid(p) or bool(p.get("campfire_lit")):
		p = build_sys.nearest_unlit_campfire(player.global_position, 3.0)
	if p == null:
		return false
	var was_lit := fog_campfire_lit
	p.set_campfire_lit(true)
	_near_unlit_fire = null
	fog_campfire_lit = true
	if not was_lit:
		if hud != null:
			hud.show_toast("篝火点燃了 — 家园里的迷雾散了（火边雾症退得更快）")
	else:
		if hud != null:
			hud.show_toast("篝火点燃了")
	FX3D.burst(self, p.global_position + Vector3(0.0, 0.4, 0.0), Color(1.0, 0.72, 0.30), 18, 2.6, 0.06, 0.55, -3.0, Vector3.UP, 75.0)
	if player.has_method("add_noise"):
		player.add_noise(4.0)
	if hud != null:
		hud.flash_button("light_fire", 0.35)
		hud.fire_prompt = ""
	if _normal_play:
		save_now("", true)
	return true



# ———————————————— v0.89 世界地图 / 划区生成局部地图 ————————————————
func _world_persist() -> void:
	if _normal_play and not worldtest_mode and player != null and not player.dead:
		save_now("", true)


func _world_create_from_panel() -> void:
	if hud == null or world_regions == null:
		return
	var p: Dictionary = hud._world_pending()
	if p.is_empty():
		hud._world_show_msg("请先在地图上框选一块不与已有区域重叠的格子")
		hud.show_toast("请先在地图上框选一块不与已有区域重叠的格子")
		return
	var r: Dictionary = world_regions.add_region(String(p["name"]), String(p["biome"]), int(p["cx"]), int(p["cz"]), int(p["cw"]), int(p["ch"]))
	if r.is_empty():
		hud._world_show_msg("这块地和已有区域重叠了，换个位置再框")
		return
	var sz: Vector2i = world_regions.region_size_m(r)
	hud.world_sel_start = Vector2i(-1, -1)
	hud.world_sel_end = Vector2i(-1, -1)
	hud.world_name_manual = false
	hud.world_name = world_regions.auto_name(String(hud.world_biome))
	hud.world_page = clampi((world_regions.regions.size() - 1) / 4, 0, 99)
	hud._world_show_msg("已创建区域「%s」%d×%dm" % [String(r["name"]), sz.x, sz.y])
	hud.show_toast("已划出区域「%s」%d×%dm — 点「进入」生成局部地图" % [String(r["name"]), sz.x, sz.y])
	_world_persist()


func _world_delete_region(id: int) -> void:
	if hud == null or world_regions == null:
		return
	if id == 0:
		hud._world_show_msg("营地·周边是初始区域，不能删除")
		return
	if active_region_id == id:
		_enter_region(0)
	if world_regions.remove_region(id):
		hud._world_show_msg("已删除该区域")
		hud.show_toast("区域已删除")
		_world_persist()


func _free_region_world_only() -> void:
	for z in _region_zombies:
		if z != null and is_instance_valid(z):
			z.queue_free()
	_region_zombies.clear()
	# 清掉局部图内可能留下的丧尸/尸体
	var origin: Vector3 = LocalRegionMapScript.REGION_ORIGIN
	for z in get_tree().get_nodes_in_group("zombies"):
		if z != null and is_instance_valid(z) and (z as Node3D).global_position.distance_to(origin) < 400.0:
			z.queue_free()
	if region_map != null and is_instance_valid(region_map):
		region_map.queue_free()
	region_map = null


func _enter_region(id: int) -> void:
	if world_regions == null or player == null:
		return
	var r: Dictionary = world_regions.region_by_id(id)
	if r.is_empty():
		return
	if hud != null and hud.world_open:
		hud.close_world()
	if id == 0:
		# 回到营地大地图
		if active_region_id != 0:
			_free_region_world_only()
			active_region_id = 0
			player.bound_min = WorldMap3D.BOUNDS_MIN
			player.bound_max = WorldMap3D.BOUNDS_MAX
			player.global_position = Vector3(_region_return_pos.x, 0.0, _region_return_pos.z)
			player.velocity = Vector3.ZERO
			_cam_pos = player.global_position + CAM_OFFSET
			_region_exit_cd = 1.2
			if hud != null:
				hud.region_info = {}
				hud.show_toast("回到营地·周边")
		return
	if active_region_id == id and region_map != null:
		return
	if active_region_id == 0:
		_region_return_pos = player.global_position
	_free_region_world_only()
	active_region_id = 0
	region_map = LocalRegionMapScript.new()
	add_child(region_map)
	region_map.build(r, player)
	active_region_id = id
	var origin: Vector3 = LocalRegionMapScript.REGION_ORIGIN
	var lr: Rect2 = region_map.walk_rect
	player.bound_min = Vector2(origin.x + lr.position.x, origin.z + lr.position.y)
	player.bound_max = Vector2(origin.x + lr.end.x, origin.z + lr.end.y)
	var spawn_local := Vector2(0.0, region_map.exit_local.y - 5.0)
	player.global_position = Vector3(origin.x + spawn_local.x, 0.05, origin.z + spawn_local.y)
	player.velocity = Vector3.ZERO
	player.yaw = PI          # 面向北（朝图内）
	player.rotation.y = PI
	_cam_pos = player.global_position + CAM_OFFSET
	_region_exit_cd = 1.2
	var sz: Vector2i = world_regions.region_size_m(r)
	var biome := String(r.get("biome", "wasteland"))
	if hud != null:
		hud.region_info = {
			"id": id, "name": String(r.get("name", "局部地图")), "biome": biome,
			"w": float(sz.x), "h": float(sz.y),
			"origin": Vector2(origin.x, origin.z), "exit": region_map.exit_local,
			"marks": region_map.map_marks,
		}
	# 按地形撒 2–4 只丧尸（避开出生点）
	var zrng := RandomNumberGenerator.new()
	zrng.seed = int(r.get("seed", 7)) + 991
	var kinds: Array = ["walker", "walker"]
	match biome:
		"woods":
			kinds = ["walker", "walker", "runner"]
		"town":
			kinds = ["walker", "walker", "runner", "brute"]
		"industrial":
			kinds = ["runner", "walker", "brute"]
		"river":
			kinds = ["walker", "walker"]
		_:
			kinds = ["walker", "walker", "runner"]
	var sp: Array = region_map.spawn_points.duplicate()
	var zi := 0
	for p in sp:
		if zi >= 4:
			break
		var lp: Vector2 = p
		if lp.distance_to(spawn_local) < 7.0:
			continue
		var kind := String(kinds[zi % kinds.size()])
		var z = spawn_zombie(kind, Vector3(origin.x + lp.x, 0.0, origin.z + lp.y), false)
		if z != null:
			_region_zombies.append(z)
		zi += 1
	if hud != null:
		hud.show_toast("进入「%s」局部地图 %d×%dm — 走到南侧绿牌出口可返回营地" % [String(r.get("name", "局部地图")), sz.x, sz.y])
	_world_persist()


func _tick_region_exit(delta: float) -> void:
	_region_exit_cd = maxf(0.0, _region_exit_cd - delta)
	if _region_exit_cd > 0.0 or region_map == null or player == null or player.dead:
		return
	var lp := Vector2(player.global_position.x - region_map.position.x, player.global_position.z - region_map.position.z)
	if lp.distance_to(region_map.exit_local) <= 1.8:
		_enter_region(0)

# —— v0.88 迷雾系统无头测试（--fogtest） ——
func _run_fog_test() -> void:
	for i in 8:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	var bs = build_sys
	bs.apply_save_data([])
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z) and (z as Node3D).global_position.distance_to(Vector3.ZERO) < 45.0:
			z.queue_free()
	player.inv["wood"] = 20
	player.hp = 100.0
	player.health_val = 100.0
	player.fog_sick = 0.0
	player.attr_flat.erase("fog_resist")
	fog_campfire_lit = false
	fog_level_now = 2
	fog_hint_stage = 0
	_fog_hint_cd = 0.0

	# 1) 开局家园也有雾（无篝火时在家也是雾线）
	player.global_position = Vector3(-3.0, 0.0, 1.8)
	_tick_fog(0.0)
	check.call("home_fog_initial", fog_level_now == 2 and not fog_campfire_lit)
	check.call("fog_visual_visible", fog_fx != null and fog_fx.fire_circle_count() == 0 and fog_fx.sheet_alpha() > 0.45)
	player.fog_sick = 0.0
	_tick_fog(1.0)
	check.call("home_fog_rate", absf(player.fog_sick - 1.1) < 0.08)

	# 2) 家园里能建篝火（但未点燃时雾不散）
	player.global_position = Vector3(-3.4, 0.0, 1.3)
	bs.cur_piece = "campfire"
	bs.mode = "build"
	var rp: Dictionary = bs.resolve_preview(Vector3(-5.0, 0.0, 1.0))
	check.call("campfire_preview_home_ok", bool(rp["ok"]) and String(rp.get("key", "")) == "c:-3,0")
	var built: bool = bs.do_build("campfire", Vector3(-5.0, 0.0, 1.0), true)
	var fp = bs.pieces.get("c:-3,0", null)
	check.call("campfire_built_unlit", built and fp != null and fp.piece_kind == "campfire" and not bool(fp.campfire_lit))
	_tick_fog(0.0)
	check.call("unlit_campfire_still_fog", fog_level_now == 2 and not fog_campfire_lit and not fog_near_fire)

	# 3) 篝火只能建在家园里（营地圈外拒绝）
	player.global_position = Vector3(12.0, 0.0, 2.0)
	var rp_out: Dictionary = bs.resolve_preview(Vector3(17.0, 0.0, 2.0))
	check.call("campfire_only_in_home", not bool(rp_out["ok"]) and String(rp_out.get("reason", "")).contains("家园"))
	player.global_position = Vector3(-3.4, 0.0, 1.3)

	# 4) 走近未点燃篝火 → HUD 底部出现「点燃篝火」→ 触摸点燃 → 家园雾散
	_tick_fog(0.0)
	_update_fire_prompt()
	check.call("fire_prompt_shows", hud.fire_prompt == "点燃篝火" and _near_unlit_fire == fp)
	hud._touch_down(1, hud._station_btn_c())
	hud._touch_up(1)
	_tick_fog(0.0)
	check.call("hud_light_fire_clears_circle", bool(fp.campfire_lit) and fog_campfire_lit and fog_level_now == 0 and hud.fire_prompt == "")
	check.call("fog_visual_fire_circle", fog_fx != null and fog_fx.fire_circle_count() == 1 and fog_fx.screen_density() < 0.01)
	fog_hint_stage = 0

	# 5) 已驱雾家园里雾症缓慢退（-1.4/s）
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.fog_sick = 20.0
	_tick_fog(1.0)
	check.call("home_clear_recovers", player.fog_sick < 19.0 and player.fog_sick > 17.6)

	# 6) 出家园 = 雾线（2 档，1.1/s）；更远 = 浓雾（3 档，2.2/s）
	player.global_position = Vector3(20.0, 0.0, 2.0)
	_tick_fog(0.0)
	check.call("outside_enters_fogline", fog_level_now == 2 and not fog_near_fire)
	player.fog_sick = 0.0
	_tick_fog(1.0)
	check.call("fogline_rate", absf(player.fog_sick - 1.1) < 0.08)
	player.global_position = Vector3(30.0, 0.0, 4.0)
	_tick_fog(0.0)
	check.call("far_is_dense_fog", fog_level_now == 3)
	check.call("fog_visual_denser_in_deep", fog_fx != null and fog_fx.densify() > 0.5 and fog_fx.sheet_alpha() > 0.6)
	player.fog_sick = 0.0
	_tick_fog(1.0)
	check.call("dense_rate", absf(player.fog_sick - 2.2) < 0.1)

	# 7) 雾症抗性属性生效（50% 抗性 → 浓雾涨速减半）
	player.global_position = Vector3(30.0, 0.0, 4.0)
	player.fog_sick = 0.0
	player.attr_flat["fog_resist"] = 0.5
	_tick_fog(1.0)
	check.call("fog_resist_attr", absf(player.fog_sick - 1.1) < 0.08)
	player.attr_flat.erase("fog_resist")

	# 8) 篝火照亮圆圈的边界（圈内无雾、圈外有雾）+ 火边快速退（-9/s）
	player.global_position = Vector3(3.0, 0.0, 1.0)   # 距篝火 (-5,1) 约 8m：在 7m 圆圈外
	_tick_fog(0.0)
	check.call("outside_fire_circle_has_fog", fog_level_now == 2 and not fog_near_fire)
	player.global_position = Vector3(-4.0, 0.0, 1.0)
	_tick_fog(0.0)
	check.call("near_fire_flag", fog_near_fire and fog_level_now == 0)
	player.fog_sick = 50.0
	player.health_val = 60.0
	player.hp = 100.0
	_tick_fog(1.0)
	check.call("fire_recovers_fast", player.fog_sick <= 41.2 and player.fog_sick >= 40.4 and player.health_val > 60.4)

	# 9) 重度（>=72）：健康在掉、开始缓掉血
	player.global_position = Vector3(30.0, 0.0, 4.0)
	_tick_fog(0.0)
	player.fog_sick = 80.0
	player.hp = 100.0
	player.health_val = 100.0
	_tick_fog(1.0)
	check.call("heavy_drains_hp_health", player.hp < 99.8 and player.hp > 99.4 and player.health_val < 99.6 and player.health_val > 99.2)

	# 10) 存档读档：篝火点燃状态与雾症一起保留
	var sp := "/tmp/zombie3d_fogtest.json"
	if FileAccess.file_exists(sp):
		DirAccess.remove_absolute(sp)
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.fog_sick = 42.0
	_tick_fog(0.0)
	var ok_s: bool = save_now(sp, true)
	player.fog_sick = 0.0
	player.global_position = Vector3(30.0, 0.0, 4.0)
	fog_campfire_lit = false
	if fp != null and is_instance_valid(fp):
		fp.set_campfire_lit(false)
	_tick_fog(0.0)
	var ok_l: bool = load_now(true, sp)
	_tick_fog(0.0)
	var fp2 = bs.pieces.get("c:-3,0", null)
	check.call("save_load_campfire_and_fog", ok_s and ok_l and fp2 != null and bool(fp2.campfire_lit) and fog_campfire_lit and absf(player.fog_sick - 42.0) < 0.1 and fog_level_now == 0)

	# 11) 拆掉篝火 → 家园重新起雾（雾又罩回家园）
	if fp2 != null and is_instance_valid(fp2):
		bs.do_demolish(fp2)
	_tick_fog(0.0)
	check.call("demolish_campfire_fog_returns", not fog_campfire_lit and bs.lit_campfires().is_empty() and fog_level_now == 2)

	print("FOGTEST_RESULT pass=%d fail=%d items=%s" % [int(cnts["pass"]), int(cnts["fail"]), ",".join(results)])


# —— v0.88 迷雾系统正式俯视角演示（--fogdemo）：开局家里有雾 → 造并点燃篝火 → 家园雾散 → 出家园起雾涨雾症 → 回火边退雾症 ——
func _setup_fogdemo() -> void:
	for z in get_tree().get_nodes_in_group("zombies"):
		z.queue_free()
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(1.0, 0.0, 2.2)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = atan2(-2.0, 1.2)
	player.rotation.y = player.yaw
	player.facing = Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
	player.model.equip_weapon("machete")
	player.model.set_gun_aim(false)
	player.hp = 100.0
	player.hp_changed.emit(player.hp, Player3D.MAX_HEALTH)
	player.satiety = 88.0
	player.health_val = 96.0
	player.fog_sick = 0.0
	player.inv["wood"] = maxi(int(player.inv.get("wood", 0)), 8)
	player.inv_changed.emit(player.inv)
	fog_campfire_lit = false
	fog_level_now = 2
	fog_hint_stage = 0
	_fog_hint_cd = 0.0
	_near_unlit_fire = null
	_fogd_t = 0.0
	_fogd_step = 0
	_fogd_done = false
	_cam_pos = player.global_position + CAM_OFFSET
	_lit_fire_positions = []
	_tick_fog(0.0)
	if hud != null:
		hud.touch_ui = true
		hud.visible = true
		hud.title_alpha = 0.0
		hud.fire_prompt = ""
		hud.fog_level_v = 2
		hud.show_toast("① 迷雾来袭：开局连家园里也有雾 — 左上雾症会慢慢涨")


func _run_fogdemo(delta: float) -> void:
	_fogd_t += delta
	match _fogd_step:
		0:
			if _fogd_t >= 1.3:
				_fogd_t = 0.0
				_fogd_step = 1
				player.inv["wood"] = int(player.inv.get("wood", 0)) + 5
				player.inv_changed.emit(player.inv)
				if build_sys != null:
					build_sys.do_build("campfire", Vector3(3.0, 0.0, 1.0), true)
				if hud != null:
					hud.show_toast("② 在家园里造一座篝火（木×5）— 还没点，雾还没散")
		1:
			if _fogd_t >= 1.3:
				_fogd_t = 0.0
				_fogd_step = 2
				player.global_position = Vector3(1.3, 0.0, 1.4)
				player.reset_motion()
				player.demo_move = Vector3.ZERO
				player.yaw = atan2(-1.7, 0.4)
				player.rotation.y = player.yaw
				player.facing = Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
				_cam_pos = player.global_position + CAM_OFFSET
				if hud != null:
					hud.show_toast("③ 走近未点燃的篝火：底部出现「点燃篝火」")
		2:
			if _fogd_t >= 1.2:
				_fogd_t = 0.0
				_fogd_step = 3
				if hud != null:
					hud._touch_down(1, hud._station_btn_c())
					hud._touch_up(1)
					hud.flash_button("light_fire", 0.4)
		3:
			if _fogd_t >= 2.4:
				_fogd_t = 0.0
				_fogd_step = 4
				if hud != null:
					hud.show_toast("④ 篝火点燃：火光照出一圈没有雾（圈外还是白雾）")
				player.demo_run = true
				player.demo_move = Vector3(1.0, 0.0, 0.0)
		4:
			var dc := Vector2(player.global_position.x, player.global_position.z).distance_to(WorldMap3D.CAMP_C)
			if dc > 19.6 or _fogd_t > 7.5:
				player.demo_move = Vector3.ZERO
				player.demo_run = false
				_fogd_t = 0.0
				_fogd_step = 5
				player.fog_sick = 71.5
				if hud != null:
					hud.show_toast("⑤ 出了火光的圆圈就是雾：雾症上涨，重度掉健康/掉血")
		5:
			if _fogd_t >= 2.2:
				_fogd_t = 0.0
				_fogd_step = 6
				if hud != null:
					hud.show_toast("⑥ 掉头回篝火：火边每秒退 9 点雾症")
				player.demo_run = true
				player.demo_move = Vector3(-1.0, 0.0, 0.0)
		6:
			var df := Vector2(player.global_position.x - 3.0, player.global_position.z - 1.0).length()
			if df < 2.6 or _fogd_t > 8.0:
				player.demo_move = Vector3.ZERO
				player.demo_run = false
				_fogd_t = 0.0
				_fogd_step = 7
				if hud != null:
					hud.show_toast("⑦ 回到火光圆圈内：雾消失，雾症快速退")
		7:
			if _fogd_t >= 5.0 and not _fogd_done:
				_fogd_done = true
				print("FOGDEMO_DONE t=%.2f fog_sick=%.1f level=%d lit=%s hp=%.1f" % [_play_secs, player.fog_sick, fog_level_now, str(fog_campfire_lit), player.hp])


# —— v0.89 世界地图 / 划区生成局部地图 无头测试（--worldtest） ——
func _run_world_test() -> void:
	for i in 8:
		await get_tree().physics_frame
	var results: Array = []
	var cnts := {"pass": 0, "fail": 0}
	var check := func(name_s: String, ok: bool) -> void:
		results.append("%s:%s" % [name_s, "OK" if ok else "FAIL"])
		cnts["pass"] = int(cnts["pass"]) + (1 if ok else 0)
		cnts["fail"] = int(cnts["fail"]) + (0 if ok else 1)
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z):
			z.queue_free()
	world_regions = WorldRegionsScript.new()
	hud.world_ref = world_regions
	hud.close_bag()
	hud.close_world()
	player.global_position = Vector3(0.0, 0.0, 10.0)
	player.hp = 100.0
	player.fog_sick = 0.0
	_tick_fog(0.0)

	# 1) 数据：默认世界 1024×1024m / 32 格 / 每格 32m，营地 128×128 居中
	check.call("world_grid_1024_cell32", is_equal_approx(WorldRegionsScript.WORLD_W, 1024.0) and is_equal_approx(WorldRegionsScript.CELL, 32.0) and WorldRegionsScript.GRID == 32)
	check.call("default_camp_region", world_regions.regions.size() == 1 and int(world_regions.regions[0]["id"]) == 0 and String(world_regions.regions[0]["biome"]) == "camp" and String(world_regions.regions[0]["name"]) == "营地·周边" and world_regions.region_size_m(world_regions.regions[0]) == Vector2i(128, 128))

	# 2) 入口：右上角小地图不可点开世界地图；底部「地图」圆钮可开；键盘 M 走同一 toggle
	var mm_hit: bool = hud._touch_down(0, hud._map_inner_rect().get_center())
	check.call("minimap_not_world_entry", not mm_hit and not hud.world_open)
	var btn_hit: bool = hud._touch_down(1, hud._map_btn_c())
	check.call("map_button_opens_world", btn_hit and hud.world_open and hud._world_click(hud._world_close_rect().get_center()) and not hud.world_open)
	hud.open_world()
	check.call("world_panel_open", hud.world_open and hud._world_close_rect().has_point(hud._world_panel_rect().position + Vector2(hud._world_panel_rect().size.x - 66.0, 36.0)))

	# 3) 拖框划区：4..6,4..6 → 3×3 格 = 96×96m；选林地并生成
	var c0: Vector2 = hud._world_cell_px(4, 4).get_center()
	var c1: Vector2 = hud._world_cell_px(6, 6).get_center()
	hud._world_click(c0)
	hud._world_drag(c1)
	hud._world_up(c1)
	check.call("drag_select_3x3", hud._world_sel_cells() == Rect2i(4, 4, 3, 3) and hud._world_sel_valid())
	hud._world_click(hud._world_biome_rect(1).get_center())   # 林地
	check.call("biome_pick_woods_auto_name", hud.world_biome == "woods" and hud.world_name == "林地-01")
	hud._world_click(hud._world_create_rect().get_center())
	var r1: Dictionary = world_regions.regions[1] if world_regions.regions.size() > 1 else {}
	check.call("create_region_96x96_woods", world_regions.regions.size() == 2 and not r1.is_empty() and String(r1["biome"]) == "woods" and String(r1["name"]) == "林地-01" and world_regions.region_size_m(r1) == Vector2i(96, 96) and hud._world_sel_cells().size.x == 0)

	# 4) 重叠不可创建（点已有区域块会直接前往，这里直接摆重叠选区验证数据层拒绝）
	hud.world_sel_start = Vector2i(5, 5)
	hud.world_sel_end = Vector2i(7, 6)
	var overlap_valid: bool = hud._world_sel_valid()
	hud._world_click(hud._world_create_rect().get_center())
	check.call("overlap_rejected", not overlap_valid and world_regions.regions.size() == 2)

	# 5) 自定义尺寸 2×2 城镇 + 键盘改名「旧城」
	hud._world_click(hud._world_cell_px(10, 4).get_center())
	hud._world_drag(hud._world_cell_px(11, 5).get_center())
	hud._world_up(hud._world_cell_px(11, 5).get_center())
	hud._world_click(hud._world_biome_rect(2).get_center())   # 城镇
	hud._world_click(hud._world_name_rect().get_center())
	hud.world_name = ""
	hud.world_name_manual = true
	for cp in [0x65E7, 0x57CE]:
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = int(cp)
		hud._world_key(ev)
	var name_ok: bool = hud._world_pending().get("name", "") == "旧城"
	hud._world_click(hud._world_create_rect().get_center())
	var r2: Dictionary = world_regions.regions[2] if world_regions.regions.size() > 2 else {}
	check.call("custom_2x2_name_kb", name_ok and world_regions.regions.size() == 3 and not r2.is_empty() and String(r2["name"]) == "旧城" and world_regions.region_size_m(r2) == Vector2i(64, 64))

	# 6) 直接点世界地图上的「林地-01」区域块 → 进入林地局部地图：真实可走场景 + 记录尺寸/小地图 + 不结算雾
	var camp_pos_before := player.global_position
	var map_block_click: bool = hud._world_click(hud._world_cell_px(4, 4, 3, 3).get_center())
	check.call("click_map_block_enters", map_block_click and not hud.world_open and active_region_id == int(r1["id"]))
	var ok_fog: bool = false
	if active_region_id == int(r1["id"]) and region_map != null:
		_tick_fog(0.016)
		ok_fog = fog_level_now == 0 and hud.fog_level_v == 0
	var origin: Vector3 = LocalRegionMapScript.REGION_ORIGIN
	check.call("enter_region_builds_map", active_region_id == int(r1["id"]) and region_map != null and region_map.get_child_count() > 20 and is_equal_approx(region_map.half.x, 48.0) and is_equal_approx(region_map.half.y, 48.0))
	check.call("player_in_region_bounds", absf(player.global_position.x - origin.x) < 5.0 and player.global_position.z > origin.z + 20.0 and player.global_position.z < origin.z + 48.0 and is_equal_approx(player.bound_max.x, origin.x + 48.0 - 1.4))
	check.call("region_hud_and_zombies", String(hud.region_info.get("name", "")) == "林地-01" and _region_zombies.size() >= 1)
	check.call("region_no_camp_fog", ok_fog)

	# 7) 在局部图里存档：区域列表写入存档；读档回营地且区域保留
	var sv: Dictionary = _collect_save()
	var sv_reg: Array = (sv.get("world_regions", {}) as Dictionary).get("regions", [])
	var save_pos: Array = (sv.get("player", {}) as Dictionary).get("pos", [0, 0, 0])
	check.call("save_world_regions", sv_reg.size() == 3 and (sv.get("world_regions", {}) as Dictionary).get("next_id", 0) == 3)
	check.call("save_in_region_uses_camp_pos", absf(float(save_pos[0]) - camp_pos_before.x) < 0.5 and absf(float(save_pos[2]) - camp_pos_before.z) < 0.5)
	var ok_load: bool = _apply_save(sv)
	check.call("load_back_to_camp_keeps_regions", ok_load and active_region_id == 0 and region_map == null and world_regions.regions.size() == 3 and hud.region_info.is_empty())

	# 8) 点世界地图上的「旧城」区域块进入城镇 64×64 局部图，再走到南侧出口门 → 自动回营地
	hud.open_world()
	hud._world_click(hud._world_cell_px(10, 4, 2, 2).get_center())
	var town_ok: bool = active_region_id == int(r2["id"]) and not hud.world_open and region_map != null and is_equal_approx(region_map.half.x, 32.0) and String(hud.region_info.get("name", "")) == "旧城"
	if town_ok:
		player.global_position = region_map.position + Vector3(region_map.exit_local.x, 0.05, region_map.exit_local.y)
		_region_exit_cd = 0.0
		_tick_region_exit(0.0)
	print("DBG2 town=",town_ok," active=",active_region_id," rm=",region_map," info=",hud.region_info," pos=",player.global_position," camp=",camp_pos_before," ret=",_region_return_pos)
	check.call("gate_exit_returns_camp", town_ok and active_region_id == 0 and region_map == null and hud.region_info.is_empty() and Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(camp_pos_before.x, camp_pos_before.z)) < 1.0)

	# 9) 地图区域块右上角 × 删除（营地无 × 不可删），右侧不再摆区域列表
	hud.open_world()
	var dbr: Rect2 = hud._world_delete_badge_rect(r2)
	var del_click: bool = hud._world_click(dbr.get_center())
	check.call("map_delete_badge", del_click and dbr.size.x > 0.0 and world_regions.region_by_id(int(r2["id"])).is_empty() and world_regions.regions.size() == 2)
	check.call("camp_no_delete_badge", hud._world_delete_badge_rect(world_regions.region_by_id(0)).size.x == 0.0)
	check.call("no_right_list_only_map_blocks", not hud.has_method("_world_row_enter_rect") and not hud.has_method("_world_row_rect"))

	# 10) 河岸地形：南侧是水，可走范围与出口自动退到水岸北侧
	var rr: Dictionary = world_regions.add_region("河湾", "river", 22, 6, 2, 4)
	_enter_region(int(rr.get("id", -1)))
	var riv_ok: bool = active_region_id == int(rr.get("id", -1)) and region_map != null and region_map.walk_rect.end.y < region_map.half.y - 8.0 and region_map.exit_local.y <= region_map.walk_rect.end.y
	check.call("river_map_water_and_bank_exit", riv_ok)
	_enter_region(0)

	# 11) 删除区域、营地不可删、清空选择、关闭按钮
	var rid_riv := int(rr.get("id", -1))
	hud.open_world()
	_world_delete_region(rid_riv)
	var n_after: int = world_regions.regions.size()
	_world_delete_region(0)
	check.call("delete_region_but_not_camp", n_after == 2 and world_regions.region_by_id(0).is_empty() == false and world_regions.regions.size() == 2)
	hud._world_click(hud._world_cell_px(2, 2).get_center())
	hud._world_click(hud._world_clear_rect().get_center())
	var cleared: bool = hud._world_sel_cells().size.x == 0
	hud._world_click(hud._world_close_rect().get_center())
	check.call("panel_clear_and_close", cleared and not hud.world_open)

	print("WORLDTEST_RESULT pass=%d fail=%d items=%s" % [int(cnts["pass"]), int(cnts["fail"]), ",".join(results)])


# —— v0.89 世界地图 + 划区生成局部地图 正式俯视角演示（--worlddemo） ——
func _setup_worlddemo() -> void:
	for z in get_tree().get_nodes_in_group("zombies"):
		if is_instance_valid(z):
			z.queue_free()
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.global_position = Vector3(0.0, 0.0, 8.0)
	player.velocity = Vector3.ZERO
	player.reset_motion()
	player.yaw = PI
	player.rotation.y = PI
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.model.equip_weapon("machete")
	player.model.set_gun_aim(false)
	player.hp = 100.0
	player.health_val = 100.0
	player.fog_sick = 0.0
	# 先点亮一座篝火：营地无雾，画面干净
	if build_sys != null:
		build_sys.apply_save_data([])
		build_sys.do_build("campfire", Vector3(-3.0, 0.0, 2.0), true)
		for pc in build_sys.pieces.values():
			if pc != null and String(pc.get("piece_kind")) == "campfire":
				pc.set_campfire_lit(true)
	_tick_fog(0.0)
	_cam_pos = player.global_position + CAM_OFFSET
	world_regions = WorldRegionsScript.new()
	hud.world_ref = world_regions
	hud.close_world()
	_wd_t = 0.0
	_wd_step = 0
	_wd_done = false
	active_region_id = 0


var _wd_t := 0.0
var _wd_step := 0
var _wd_done := false
var _wd_region_id := -1


func _wd_cell_canvas(cx: int, cz: int, cw: int = 1, ch: int = 1) -> Vector2:
	var mr: Rect2 = hud._world_map_rect()
	var side: float = mr.size.x / float(WorldRegionsScript.GRID)
	return Vector2(mr.position.x + (float(cx) + float(cw) * 0.5) * side, mr.position.y + (float(cz) + float(ch) * 0.5) * side)


func _run_worlddemo(delta: float) -> void:
	if _wd_done:
		return
	_wd_t += delta
	match _wd_step:
		0:
			if _wd_t >= 1.0:
				_wd_t = 0.0
				_wd_step = 1
				# ① 点底部「地图」圆钮打开世界地图
				hud._touch_down(1, hud._map_btn_c())
				hud._touch_up(1)
				hud.show_toast("① 点底部「地图」圆钮打开世界地图（右上角小地图只做显示，不可点）")
		1:
			if _wd_t >= 1.8:
				_wd_t = 0.0
				_wd_step = 2
				# ② 拖框划 3×3 格（96×96m）
				var a := _wd_cell_canvas(19, 10)
				var b := _wd_cell_canvas(21, 12)
				hud._world_click(a)
				hud._world_drag(b)
				hud._world_up(b)
				hud.show_toast("② 在世界地图上拖框圈地：3×3 格 = 96×96m（尺寸按需，不固定 128×128）")
		2:
			if _wd_t >= 1.6:
				_wd_t = 0.0
				_wd_step = 3
				# ③ 选地形「林地」
				hud._world_click(hud._world_biome_rect(1).get_center())
				hud.show_toast("③ 选地形类型「林地」→ 自动命名「林地-01」")
		3:
			if _wd_t >= 1.5:
				_wd_t = 0.0
				_wd_step = 4
				# ④ 点「生成局部地图」
				hud._world_click(hud._world_create_rect().get_center())
				if world_regions.regions.size() > 1:
					_wd_region_id = int(world_regions.regions[1]["id"])
				hud.show_toast("④ 点「生成局部地图」—— 区域写入世界地图并随存档保存")
		4:
			if _wd_t >= 1.7:
				_wd_t = 0.0
				_wd_step = 5
				# ⑤ 直接点地图上的区域块/图标 → 进入生成的林地局部地图
				hud._world_click(_wd_cell_canvas(20, 11))
				hud.show_toast("⑤ 直接点地图上的「林地-01」图标前往 —— 不需要右侧列表")
		5:
			if _wd_t >= 1.4:
				_wd_t = 0.0
				_wd_step = 6
				player.demo_move = Vector3(0.0, 0.0, -1.0)
				player.demo_run = false
		6:
			if _wd_t >= 2.6:
				_wd_t = 0.0
				_wd_step = 7
				player.demo_move = Vector3.ZERO
				hud.show_toast("⑥ 局部地图里有林地、石头与丧尸；右上角小地图切成当前局部图")
		7:
			if _wd_t >= 1.5:
				_wd_t = 0.0
				_wd_step = 8
				# ⑦ 再开世界地图：当前区域金框标出，直接点地图上的图标前往
				hud.open_world()
				hud.show_toast("⑦ 再开世界地图：所有区域都摆在地图上，金框=当前所在，点图标直接前往")
		8:
			if _wd_t >= 2.2:
				_wd_t = 0.0
				_wd_step = 9
				hud._world_click(_wd_cell_canvas(15, 15))
				hud.show_toast("⑧ 直接点地图上的「营地·周边」图标 → 回到营地")
		9:
			if _wd_t >= 2.0:
				_wd_t = 0.0
				_wd_step = 10
				_wd_done = true
				print("WORLDDEMO_DONE active=%d regions=%d" % [active_region_id, world_regions.regions.size()])
