extends Node3D
## 《废土孤影》3D 原型 · 第一章试验场
## 俯视 3D 镜头，程序化低模角色与场景。加 `-- --demo` 走自动演示（配 --write-movie 录屏）。

const WORLD_SIZE := 96.0
const CAM_OFFSET := Vector3(0.0, 9.8, 8.0)
const CAM_LOOK_Y := 1.1
# 移动时镜头滞后缓动（v0.14）：镜头目标点往速度反方向拖 CAM_LAG_TIME 秒·移速（跑满速约拖后 0.17m ≈ 镜头距离的 1.4%）
# 觉得影响操作把它改成 false 就完全关闭
const CAM_LAG_ENABLED := true
const CAM_LAG_TIME := 0.03

const ROAD_PTS := [
	Vector2(-48, 9), Vector2(-34, 6), Vector2(-22, 3.5), Vector2(-11, 2.2), Vector2(-3, 1.0), Vector2(4, -0.8),
	Vector2(9, -5), Vector2(13, -11), Vector2(20, -19), Vector2(30, -27), Vector2(48, -36),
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
var dragaim_mode := false     # 右指按住拖动瞄准、推出阈值才射击演示（--dragaim）
var _drag_t := 0.0
var _drag_mask := 0
var _drag_spawned := false
var _drag_spawn_t := 0.0
var _aim_gizmo: Node3D = null
var _aim_gizmo_mat: StandardMaterial3D = null
var _sg_t := 0.0
var slashrange_mode := false  # 柴刀去刀光与命中扇形范围验收（--slashrange）
var _sr_t := 0.0
var _sr_stage := 0
var _sr_mask := 0
var _sr_dummies: Array = []
var _sr_gizmo: Node3D
var _sr_fill_mat: StandardMaterial3D
var _sr_edge_mat: StandardMaterial3D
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
	mobgun_close = "--mobgunclose" in OS.get_cmdline_user_args()
	sgdemo_mode = "--sgdemo" in OS.get_cmdline_user_args() or "--sgclose" in OS.get_cmdline_user_args()
	sgdemo_close = "--sgclose" in OS.get_cmdline_user_args()
	dragaim_mode = "--dragaim" in OS.get_cmdline_user_args()
	topwalk_mode = "--topwalk" in OS.get_cmdline_user_args()
	_build_env()
	_build_ground()
	_build_grass()
	if mobgun_close or sgdemo_close:
		var gm := get_node_or_null("Grass")
		if gm != null:
			gm.visible = false
	_build_props()
	_build_scatter()
	_spawn_player()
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
	if dragaim_mode:
		player.demo_control = false
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.model.equip_weapon("machete")
		player.model.set_gun_aim(false)
		_build_drag_aim_gizmo()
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
	_build_hud()
	if slashrange_mode:
		_setup_slashrange()
	if mobgun_close or sgdemo_close:
		hud.visible = false
	if zomdemo_mode or mapdemo_mode or zomidle_mode or zomwalk_mode or zomdown_mode or gunpose_mode:
		hud.visible = false
	if not showcase_mode:
		_sfx_pick = AudioStreamPlayer.new()
		_sfx_pick.stream = load("res://assets/audio/pickup.wav")
		_sfx_pick.volume_db = -6.0
		add_child(_sfx_pick)
	if showcase_mode:
		hud.visible = false
		if "--gait" in OS.get_cmdline_user_args():
			_showcase_t = 8.0   # 预览用：直接跳到走/跑跟拍段
		if "--crouch" in OS.get_cmdline_user_args():
			_showcase_t = 12.0  # 预览用：直接跳到蹲伏段落
		if "--gather" in OS.get_cmdline_user_args():
			_showcase_t = 18.85  # 预览用：直接跳到砍树/挖矿段落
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
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.15, 0.23, 0.42)
	sm.sky_horizon_color = Color(0.90, 0.62, 0.40)
	sm.sky_curve = 0.12
	sm.ground_bottom_color = Color(0.09, 0.09, 0.08)
	sm.ground_horizon_color = Color(0.50, 0.40, 0.30)
	sm.sun_angle_max = 8.0
	sm.sun_curve = 0.1
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.66
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.64, 0.59, 0.52)
	env.fog_light_energy = 0.6
	env.fog_density = 0.004
	env.fog_sky_affect = 0.2
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.90, 0.76)
	sun.light_energy = 1.15
	sun.rotation_degrees = Vector3(-46.0, -40.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 1.6
	add_child(sun)


func _build_ground() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	var pm := PlaneMesh.new()
	pm.size = Vector2(WORLD_SIZE, WORLD_SIZE)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/tex/ground.png")
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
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
	var best := 1e9
	for i in range(ROAD_PTS.size() - 1):
		var a: Vector2 = ROAD_PTS[i]
		var b: Vector2 = ROAD_PTS[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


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
	mm.instance_count = 5600
	var i := 0
	var guard := 0
	while i < mm.instance_count and guard < 60000:
		guard += 1
		var x := rng.randf_range(-44.0, 44.0)
		var z := rng.randf_range(-44.0, 36.0)
		if _dist_to_road(Vector2(x, z)) < 2.6:
			continue
		if x > -16.5 and x < -7.5 and z > -14.0 and z < -8.0:
			continue
		var s := rng.randf_range(0.6, 1.5)
		var sy := rng.randf_range(0.7, 1.45) * s
		var b := Basis().rotated(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, sy, s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(x, 0.15 * sy, z)))
		var dry := rng.randf()
		var col: Color
		if dry < 0.14:
			col = Color(0.24, 0.20, 0.07).lerp(Color(0.32, 0.26, 0.10), rng.randf())
		else:
			col = Color(0.09, 0.17, 0.05).lerp(Color(0.20, 0.27, 0.09), rng.randf())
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
			if absf(x) > 44.0 or absf(z) > 44.0 or _in_clearing(x, z) or _in_shack_zone(x, z):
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
		if _in_clearing(x2, z2) or _in_shack_zone(x2, z2):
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
		if _in_clearing(x3, z3) or _in_shack_zone(x3, z3):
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


# —————————————————— 玩家 / 镜头 / HUD ——————————————————

func _spawn_player() -> void:
	player = Player3D.new()
	player.name = "Player"
	add_child(player)
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.rotation.y = 0.0
	player.yaw = 0.0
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
	player.hp_changed.connect(_on_hp_changed)
	player.inv_changed.connect(_on_inv_changed)
	player.hurt.connect(_on_player_hurt)
	hud.set_hp(player.hp, Player3D.MAX_HP)
	hud.set_inv(player.inv)
	hud.player = player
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
	return "+%d 石头" % n


# 掉落生成 → 弹出落地 → 飞向角色拾取 → 入包 + 飘字“+资源×N”（v0.15）
func _on_collected(kind: String, amount: int, pos: Vector3) -> void:
	if player == null:
		return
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


func _on_zombie_died(_z: Zombie3D) -> void:
	kills += 1
	if hud != null:
		hud.set_kills(kills)
	_shake = maxf(_shake, 0.5)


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
	if action == "tap_fire":
		if player != null and not player.model.is_switching():
			player.tap_fire_once()
		return
	if player == null:
		return
	match action:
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

# ———— 右指按住拖动瞄准：同步 HUD 状态到玩家 + 地面瞄准线 + --dragaim 演示 ————
func _sync_hud_drag_and_fire() -> void:
	if hud == null or player == null:
		return
	player.drag_aim_active = hud.aim_drag_active
	player.drag_aim_firing = hud.aim_drag_firing
	if hud.aim_drag_active and hud.aim_drag_dir.length() > 0.05 and cam != null:
		var cb := cam.global_transform.basis
		var rx := Vector3(cb.x.x, 0.0, cb.x.z).normalized()
		var cy := Vector3(cb.z.x, 0.0, cb.z.z).normalized()   # 相机 +Z 朝向镜头外侧（屏幕下方世界方向）
		player.drag_aim_dir = (rx * hud.aim_drag_dir.x + cy * hud.aim_drag_dir.y).normalized()
	else:
		player.drag_aim_dir = Vector3.ZERO
	if not player.demo_control:
		player.touch_move = hud.move_vec
		player.touch_fire = hud.fire_held and (not hud.aim_drag_active or hud.aim_drag_firing)
		player.ui_block_mouse = hud._mouse_ui or hud._joy_id == -2 or hud._fire_id == -2

func _build_drag_aim_gizmo() -> void:
	if _aim_gizmo != null:
		return
	_aim_gizmo = Node3D.new()
	_aim_gizmo.name = "DragAimLine"
	add_child(_aim_gizmo)
	_aim_gizmo_mat = StandardMaterial3D.new()
	_aim_gizmo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_gizmo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_gizmo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_aim_gizmo_mat.disable_receive_shadows = true
	_aim_gizmo_mat.albedo_color = Color(1.0, 0.78, 0.28, 0.5)
	var pts := PackedVector3Array()
	_quad_strip(pts, Vector3(-0.028, 0.06, -0.55), Vector3(0.028, 0.06, -0.55), Vector3(0.028, 0.06, -4.15), Vector3(-0.028, 0.06, -4.15))
	_quad_strip(pts, Vector3(-0.34, 0.06, -3.85), Vector3(-0.24, 0.06, -3.92), Vector3(0.02, 0.06, -4.48), Vector3(-0.06, 0.06, -4.38))
	_quad_strip(pts, Vector3(0.34, 0.06, -3.85), Vector3(0.24, 0.06, -3.92), Vector3(0.06, 0.06, -4.38), Vector3(-0.02, 0.06, -4.48))
	var am := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = _aim_gizmo_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim_gizmo.add_child(mi)
	_aim_gizmo.visible = false

func _update_aim_gizmo() -> void:
	if _aim_gizmo == null:
		return
	var on: bool = player != null and player.drag_aim_active and player.drag_aim_dir.length() > 0.05 and player.model.is_gun_equipped()
	_aim_gizmo.visible = on
	if on:
		# 瞄准线起点与方向取真实枪口水平射线，保证地面线就是子弹实际飞行线
		var wb := player.model.weapon.global_transform.basis.orthonormalized() if player.model.weapon != null else Basis.IDENTITY
		var bd: Vector3 = -wb.z
		bd = Vector3(bd.x, 0.0, bd.z)
		bd = bd.normalized() if bd.length() > 0.05 else player.drag_aim_dir
		var wpos: Vector3 = player.model.weapon.global_position if player.model.weapon != null else player.global_position
		_aim_gizmo.global_position = Vector3(wpos.x, player.global_position.y, wpos.z)
		_aim_gizmo.rotation.y = atan2(-bd.x, -bd.z)
		_aim_gizmo_mat.albedo_color = Color(1.0, 0.36, 0.18, 0.85) if player.drag_aim_firing else Color(1.0, 0.80, 0.30, 0.52)

func _drag_wdir(dv: Vector2) -> Vector3:
	if cam == null:
		return Vector3(dv.x, 0.0, dv.y).normalized()
	var cb := cam.global_transform.basis
	var rx := Vector3(cb.x.x, 0.0, cb.x.z).normalized()
	var cy := Vector3(cb.z.x, 0.0, cb.z.z).normalized()
	return (rx * dv.x + cy * dv.y).normalized()

func _spawn_drag_cluster(dv: Vector2, dists: Array) -> void:
	var d := _drag_wdir(dv)
	var side := Vector3(-d.z, 0.0, d.x)
	for i in range(dists.size()):
		var dd := float(dists[i])
		var lat := (float(i % 2) * 2.0 - 1.0) * 0.22
		var z := spawn_zombie("walker", player.global_position + d * dd + side * lat, false)
		if z != null:
			z.player = null
			z.aggro_range = 0.0
			_gun_targets.append(z)

func _muzzle_ground_origin() -> Vector3:
	if player.model.weapon != null:
		var wpos: Vector3 = player.model.weapon.global_position
		return Vector3(wpos.x, player.global_position.y, wpos.z)
	return player.global_position

func _spawn_drag_clusters() -> void:
	# 段 1 霰弹靶：近距摆在枪口水平射线附近，鹿弹一发散射能密集命中
	var org := _muzzle_ground_origin()
	var d1 := _drag_wdir(Vector2(66.0, -28.0))
	var s1 := Vector3(-d1.z, 0.0, d1.x)
	for spec in [[3.5, -0.08], [3.85, 0.12], [4.3, 0.0]]:
		var z := spawn_zombie("walker", org + d1 * float(spec[0]) + s1 * float(spec[1]), false)
		if z != null:
			z.player = null
			z.aggro_range = 0.0
	# 段 4 步枪扫射靶：沿「推出左前」到「扫向正上」的扇面弧均匀摆一排 7 只，演示手指扫动带动弹流扫过
	var dir_b := _drag_wdir(Vector2(-72.0, -24.0))
	var dir_c := _drag_wdir(Vector2(-30.0, -72.0))
	var a0 := atan2(dir_b.x, dir_b.z)
	var a1 := atan2(dir_c.x, dir_c.z)
	for i in range(7):
		var u := float(i) / 6.0
		var ang := lerp_angle(a0, a1, u)
		var dir := Vector3(sin(ang), 0.0, cos(ang))
		var z2 := spawn_zombie("walker", player.global_position + dir * 4.4, false)
		if z2 != null:
			z2.player = null
			z2.aggro_range = 0.0
	# 轻点辅助段：正前方近处 1 只
	_sg_spawn_pack([Vector3(0.3, 0.0, -3.8)])

func _run_dragaim(delta: float) -> void:
	if not _drag_spawned:
		_drag_spawn_t += delta
		if _drag_spawn_t >= 0.85:
			# 等第 4 格猎枪装备与站姿混合完成后，按当时真实枪口水平位置生成靶群
			_drag_spawned = true
			_spawn_drag_clusters()
	_drag_t += delta
	var t := _drag_t
	if t >= 1.55 and (_drag_mask & 64) == 0:
		_drag_mask |= 64
		hud.show_toast("圈内拖动：只瞄准，不开枪")
	if t >= 3.32 and (_drag_mask & 128) == 0:
		_drag_mask |= 128
		hud.show_toast("推出外圈：开枪！拉完栓才打下一发")
	if t >= 5.10 and (_drag_mask & 256) == 0:
		_drag_mask |= 256
		hud.show_toast("没推出阈值就松手：不补枪")
	if t >= 9.75 and (_drag_mask & 512) == 0:
		_drag_mask |= 512
		hud.show_toast("步枪：推外圈连发，不松手拖动扫射")
	if t >= 0.45 and (_drag_mask & 1) == 0:
		_drag_mask |= 1
		hud.trigger_ui("slot_shotgun")
	if t >= 7.00 and (_drag_mask & 2) == 0:
		_drag_mask |= 2
		hud._touch_down(0, hud._fire_c())
	if t >= 7.10 and (_drag_mask & 4) == 0:
		_drag_mask |= 4
		hud._touch_up(0)
	if t >= 8.40 and (_drag_mask & 8) == 0:
		_drag_mask |= 8
		var sr: Rect2 = hud._slot_rect(1)
		hud._touch_down(1, sr.get_center())
	if t >= 8.44 and (_drag_mask & 16) == 0:
		_drag_mask |= 16
		hud._touch_up(1)

	# 段 1：猎枪先在阈值内瞄准 1s 不射击，再推出阈值（66,-28）按住 1.1s 打两枪+拉栓，4.35s 松手
	if t >= 1.50 and t < 4.35:
		_drive_drag_finger(0, [
			[1.50, Vector2(0, 0)], [1.95, Vector2(28, -11)], [2.95, Vector2(28, -11)],
			[3.32, Vector2(66, -28)], [4.35, Vector2(66, -28)],
		], t)
	elif t >= 4.35 and t < 5.00 and hud._fire_id == 0:
		hud._touch_up(0)

	# 段 2：按住拖到阈值内（(-24,26) 约 35px < 46px）瞄准后原圈松手 → 全程一发不开
	if t >= 5.00 and t < 6.35:
		_drive_drag_finger(0, [
			[5.00, Vector2(0, 0)], [5.45, Vector2(-24, 26)], [6.35, Vector2(-24, 26)],
		], t)
	elif t >= 6.35 and t < 6.90 and hud._fire_id == 0:
		hud._touch_up(0)

	# 段 4：步枪阈值内瞄准（不射击）→ 推到左前阈值外连发 → 不松手扫向正上 → 松手即停
	if t >= 9.60 and t < 13.35:
		_drive_drag_finger(0, [
			[9.60, Vector2(0, 0)], [10.00, Vector2(26, 18)], [10.80, Vector2(26, 18)],
			[11.15, Vector2(-72, -24)], [11.75, Vector2(-72, -24)],
			[12.10, Vector2(-50, -52)], [12.65, Vector2(-50, -52)],
			[12.95, Vector2(-30, -72)], [13.35, Vector2(-30, -72)],
		], t)
	elif t >= 13.35 and t < 13.70 and hud._fire_id == 0:
		hud._touch_up(0)

	if t >= 13.85 and (_drag_mask & 32) == 0:
		_drag_mask |= 32
		hud.show_toast("拖动瞄准：推过外圈才开枪 · 圈内瞄准不射击")

func _drive_drag_finger(idx: int, keys: Array, t: float) -> void:
	var off: Vector2 = keys[0][1]
	if t >= float(keys[keys.size() - 1][0]):
		off = keys[keys.size() - 1][1]
	else:
		for i in range(keys.size() - 1):
			var t0 := float(keys[i][0])
			var t1 := float(keys[i + 1][0])
			if t >= t0 and t <= t1:
				var u := (t - t0) / maxf(t1 - t0, 0.001)
				u = u * u * (3.0 - 2.0 * u)
				off = (keys[i][1] as Vector2).lerp(keys[i + 1][1] as Vector2, u)
				break
	var pos: Vector2 = hud._fire_c() + off
	if hud._fire_id != idx:
		hud._touch_down(idx, hud._fire_c())
		hud._update_fire_drag(pos)
	else:
		hud._update_fire_drag(pos)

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
	if player != null:
		_update_occlusion()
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
	if dragaim_mode and cam != null and player != null:
		_run_dragaim(delta)
		_sync_hud_drag_and_fire()
		_update_aim_gizmo()
	if sgdemo_mode and cam != null and player != null:
		_run_sgdemo(delta)
		if sgdemo_close:
			_sync_hud_drag_and_fire()
			return
	if slashrange_mode and cam != null and player != null:
		_run_slashrange(delta)
		return
	if hud != null and player != null and not showcase_mode:
		hud.prompt = player.gather_prompt
	_sync_hud_drag_and_fire()
	_update_aim_gizmo()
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
			cam.v_offset = sin(_time * 53.0 + 1.3) * 0.16 * _shake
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
		hud.show_toast("琥珀扇形 = 柴刀命中范围（去刀光）")

	# 测试靶：前 3 只在范围内（应出伤害数字），后 5 只在距离外/扇形角度外/正后方（不应出伤害）
	var specs := [
		["A", 1.15, 0.0],
		["B", 1.50, -42.0],
		["C", 1.50, 42.0],
		["D", 1.95, 18.0],
		["E", 2.35, -16.0],
		["F", 1.35, 85.0],
		["G", 1.35, -85.0],
		["H", 0.85, 180.0],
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
			_sr_dummies.append(z)
	_build_slash_range_gizmo()
	cam.global_position = Vector3(0.0, 8.8, 8.8)
	cam.look_at(Vector3(0.0, 0.3, 0.55), Vector3.UP)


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
	for z in _sr_dummies:
		if is_instance_valid(z):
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

	# 7.0–7.8s 角色往前走一步：原本在范围外的 D（1.95m）进入扇形后，下一刀即被命中
	if t >= 7.0 and t < 7.8:
		var k := smoothstep(7.0, 7.8, t)
		player.global_position = Vector3(0.0, 0.0, 1.0).lerp(Vector3(0.10, 0.0, 0.55), k)
		player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)

	# 固定节奏挥砍（每次 0.46s 间隔，大于 ATTACK_DUR 0.46 不卡冷却）
	var swing_times := [2.0, 3.6, 5.2, 8.4, 9.8]
	for i in range(swing_times.size()):
		if t >= float(swing_times[i]) and (_sr_mask & (1 << i)) == 0:
			_sr_mask |= (1 << i)
			player.try_attack()

	if t >= 0.3 and _sr_stage == 0:
		_sr_stage = 1
		hud.show_toast("前 3 刀：扇形内 3 只出伤害，其余 5 只不动")
	elif t >= 7.0 and _sr_stage == 1:
		_sr_stage = 2
		hud.show_toast("角色往前走一步：外侧靶进入范围")

	# 相机略高于默认，完整看清地面扇形和周围 8 个测试靶
	cam.global_position = cam.global_position.lerp(player.global_position + Vector3(0.0, 8.6, 7.5), clampf(delta * 6.0, 0.0, 1.0))
	cam.look_at(player.global_position + Vector3(0.0, 0.3, -0.35), Vector3.UP)
